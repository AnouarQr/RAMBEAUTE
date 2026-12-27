-- RAM BEAUTÉ control panel: products, stock, delivery cities, settings, statistics.
-- Run after 1-schema.sql and 2-add-owner.sql. Safe to run again: it never overwrites your products or settings.
create table if not exists public.products (
  id text primary key check (id ~ '^[a-z0-9-]{1,40}$'),
  category smallint not null check (category between 0 and 3),
  name_ar text not null check (char_length(name_ar) between 1 and 80),
  name_fr text not null check (char_length(name_fr) between 1 and 80),
  desc_ar text not null default '' check (char_length(desc_ar) <= 600),
  desc_fr text not null default '' check (char_length(desc_fr) <= 600),
  price integer not null check (price between 1 and 1000000),
  old_price integer check (old_price > price),
  stock integer check (stock >= 0), -- empty = not counted
  photos jsonb not null default '[]' check (jsonb_typeof(photos) = 'array'),
  facts jsonb not null default '[]' check (jsonb_typeof(facts) = 'array'),
  active boolean not null default true,
  featured boolean not null default false,
  position integer not null default 0,
  created_at timestamptz not null default now()
);
create table if not exists public.cities (
  id bigint generated always as identity primary key,
  name_ar text not null check (char_length(name_ar) between 1 and 60),
  name_fr text not null check (char_length(name_fr) between 1 and 60),
  fee integer check (fee >= 0), -- empty = confirmed by phone
  active boolean not null default true,
  position integer not null default 0
);
create table if not exists public.settings (
  one boolean primary key default true check (one),
  data jsonb not null default '{}' check (jsonb_typeof(data) = 'object')
);
insert into public.settings default values on conflict do nothing;
alter table public.orders add column if not exists fee integer check (fee >= 0);
alter table public.orders add column if not exists note text not null default '' check (char_length(note) <= 500);
create table if not exists public.order_events (
  id bigint generated always as identity primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  at timestamptz not null default now(),
  status text not null
);
create index if not exists order_events_order on public.order_events (order_id, at);

-- Everything the shop shows. Hidden products and exact stock stay private.
create or replace function public.catalog() returns jsonb
language sql stable security invoker set search_path = '' as $$
select jsonb_build_object(
  'products', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'category', category, 'name', jsonb_build_array(name_ar, name_fr),
     'desc', jsonb_build_array(desc_ar, desc_fr), 'price', price, 'old', old_price, 'max', least(coalesce(stock, 10), 10),
     'photos', photos, 'facts', facts, 'featured', featured) order by position, created_at) from public.products where active), '[]'),
  'cities', coalesce((select jsonb_agg(jsonb_build_array(name_ar, name_fr, fee) order by position, id) from public.cities where active), '[]'),
  'settings', (select data from public.settings))
$$;

-- Called only by the website's server. Names, prices, stock and delivery fee come from the tables, never from the browser.
drop function if exists public.create_order(text,text,text,text,text,text,text,jsonb,integer,text);
create or replace function public.place_order(
  p_key text, p_reference text, p_lang text, p_name text, p_phone text, p_city text, p_address text, p_items jsonb, p_ip_hash text
) returns jsonb language plpgsql security invoker set search_path = '' as $$
declare o public.orders; list jsonb; asked integer; subtotal integer; delivery integer; free_from integer;
begin
  perform pg_advisory_xact_lock(hashtext(p_key));
  select * into o from public.orders where request_key = p_key;
  if found then return jsonb_build_object('reference', o.reference, 'total', o.total, 'fee', o.fee, 'created', false); end if;
  -- One at a time per connection and per phone, so a burst sent at the same instant cannot slip past the limits.
  perform pg_advisory_xact_lock(1, hashtext(p_ip_hash));
  perform pg_advisory_xact_lock(2, hashtext(p_phone));
  if (select count(*) from public.orders where ip_hash = p_ip_hash and created_at > now() - interval '1 hour') >= 20
  or (select count(*) from public.orders where phone = p_phone and created_at > now() - interval '1 hour') >= 5 then
    raise exception 'rate_limited';
  end if;
  select count(*) into asked from jsonb_to_recordset(p_items) as i(id text, quantity integer);
  select jsonb_agg(jsonb_build_object('id', p.id, 'name_ar', p.name_ar, 'name_fr', p.name_fr, 'price', p.price, 'quantity', i.quantity, 'photo', p.photos->>0) order by p.position),
         sum(p.price * i.quantity)
    into list, subtotal
    from jsonb_to_recordset(p_items) as i(id text, quantity integer)
    join public.products p on p.id = i.id
    where p.active and i.quantity between 1 and 10 and (p.stock is null or p.stock >= i.quantity);
  if asked = 0 or list is null or jsonb_array_length(list) <> asked then raise exception 'sold_out'; end if;
  select c.fee into delivery from public.cities c where c.active and (c.name_fr = p_city or c.name_ar = p_city) limit 1;
  select nullif(data->>'free_from', '')::integer into free_from from public.settings;
  if subtotal >= free_from then delivery := 0; end if;
  insert into public.orders (reference, request_key, lang, customer_name, phone, city, address, items, fee, total, ip_hash)
  values (p_reference, p_key, p_lang, p_name, p_phone, p_city, p_address, list, delivery, subtotal + coalesce(delivery, 0), p_ip_hash)
  returning * into o;
  insert into public.order_events (order_id, status) values (o.id, 'new');
  return jsonb_build_object('reference', o.reference, 'total', o.total, 'fee', o.fee, 'created', true);
end $$;

-- Stock goes down when an order is confirmed and comes back if it is cancelled.
create or replace function public.set_status(p_id uuid, p_from text, p_to text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.orders; i record; held boolean; hold boolean;
begin
  if not public.is_owner() then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into o from public.orders where id = p_id for update;
  if not found or o.status <> p_from then raise exception 'changed'; end if;
  if not (case p_from when 'new' then p_to in ('confirmed','cancelled') when 'confirmed' then p_to in ('shipped','cancelled','new')
    when 'shipped' then p_to in ('delivered','cancelled') when 'delivered' then p_to = 'cancelled' when 'cancelled' then p_to = 'new' else false end) then
    raise exception 'not_allowed';
  end if;
  held := p_from in ('confirmed','shipped','delivered'); hold := p_to in ('confirmed','shipped','delivered');
  if held <> hold then
    for i in select x.id, sum(x.quantity)::integer as n from jsonb_to_recordset(o.items) as x(id text, quantity integer) group by x.id order by x.id loop
      update public.products set stock = stock + case when hold then -i.n else i.n end
        where id = i.id and stock is not null and (not hold or stock >= i.n);
      if not found and hold and exists (select 1 from public.products where id = i.id and stock is not null) then raise exception 'no_stock'; end if;
    end loop;
  end if;
  update public.orders set status = p_to where id = p_id;
  insert into public.order_events (order_id, status) values (p_id, p_to);
end $$;

create or replace function public.dashboard(p_days integer) returns jsonb
language sql stable security invoker set search_path = '' as $$
with zone as (select (now() at time zone 'Africa/Casablanca')::date as today, least(greatest(p_days, 1), 366) as n),
o as (select *, (created_at at time zone 'Africa/Casablanca')::date as d from public.orders
      where created_at > now() - make_interval(days => 2 * (select n from zone) + 1)),
cur as (select o.* from o, zone where d > today - n), prev as (select o.* from o, zone where d <= today - n and d > today - 2 * n),
lines as (select i.* , cur.id as oid from cur, jsonb_to_recordset(cur.items) as i(id text, name_ar text, name_fr text, price integer, quantity integer) where cur.status <> 'cancelled')
select jsonb_build_object(
  'now', (select jsonb_build_object('orders', count(*), 'sales', coalesce(sum(total) filter (where status <> 'cancelled'), 0), 'kept', count(*) filter (where status <> 'cancelled'), 'cancelled', count(*) filter (where status = 'cancelled'), 'delivered', coalesce(sum(total) filter (where status = 'delivered'), 0)) from cur),
  'before', (select jsonb_build_object('orders', count(*), 'sales', coalesce(sum(total) filter (where status <> 'cancelled'), 0), 'kept', count(*) filter (where status <> 'cancelled'), 'cancelled', count(*) filter (where status = 'cancelled')) from prev),
  'days', (select jsonb_agg(jsonb_build_object('d', g.d::date, 'orders', coalesce(c.k, 0), 'sales', coalesce(c.s, 0)) order by g.d)
     from zone, generate_series((today - n + 1)::timestamp, today::timestamp, interval '1 day') as g(d)
     left join (select d, count(*) k, sum(total) s from cur where status <> 'cancelled' group by d) c on c.d = g.d::date),
  'products', (select coalesce(jsonb_agg(x), '[]') from (select id, max(name_ar) name_ar, max(name_fr) name_fr, sum(quantity) n, sum(price * quantity) sales from lines group by id order by sum(quantity) desc, id limit 5) x),
  'cities', (select coalesce(jsonb_agg(x), '[]') from (select city, count(*) n from cur where status <> 'cancelled' group by city order by count(*) desc, city limit 5) x),
  'todo', jsonb_build_object(
     'fresh', (select count(*) from public.orders where status = 'new'),
     'late', (select count(*) from public.orders where status = 'new' and created_at < now() - interval '24 hours'),
     'pack', (select count(*) from public.orders where status = 'confirmed'),
     'road', (select count(*) from public.orders r where status = 'shipped' and coalesce((select max(at) from public.order_events e where e.order_id = r.id), created_at) < now() - interval '7 days'),
     'low', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name_ar', name_ar, 'name_fr', name_fr, 'stock', stock) order by stock, position), '[]') from public.products where active and stock <= 3),
     'nophoto', (select count(*) from public.products where active and jsonb_array_length(photos) = 0),
     'nofee', (select count(*) from public.cities where active and fee is null)))
$$;

create or replace function public.customers(p_find text, p_limit integer) returns jsonb
language sql stable security invoker set search_path = '' as $$
select coalesce(jsonb_agg(x), '[]') from (
  select phone, (array_agg(customer_name order by created_at desc))[1] as name, (array_agg(city order by created_at desc))[1] as city,
    count(*) as orders, count(*) filter (where status = 'delivered') as delivered, count(*) filter (where status = 'cancelled') as cancelled,
    coalesce(sum(total) filter (where status = 'delivered'), 0) as spent, max(created_at) as last
  from public.orders where p_find = '' or phone like '%' || p_find || '%' or customer_name ilike '%' || p_find || '%'
  group by phone order by max(created_at) desc limit least(p_limit, 1000)) x
$$;
create or replace function public.phone_history(p_phones text[]) returns jsonb
language sql stable security invoker set search_path = '' as $$
select coalesce(jsonb_object_agg(phone, h), '{}') from (select phone, jsonb_build_object('orders', count(*), 'delivered', count(*) filter (where status = 'delivered'), 'cancelled', count(*) filter (where status = 'cancelled')) h
  from public.orders where phone = any(p_phones) group by phone) x
$$;

-- Permissions
alter table public.products enable row level security;
alter table public.cities enable row level security;
alter table public.settings enable row level security;
alter table public.order_events enable row level security;
do $$ declare n text; begin
  foreach n in array array['products','cities','settings'] loop
    execute format('drop policy if exists "owner manages" on public.%I', n);
    execute format('create policy "owner manages" on public.%I for all to authenticated using ((select public.is_owner())) with check ((select public.is_owner()))', n);
  end loop;
end $$;
drop policy if exists "owner reads events" on public.order_events;
create policy "owner reads events" on public.order_events for select to authenticated using ((select public.is_owner()));
revoke all on public.products, public.cities, public.settings, public.order_events from anon, authenticated;
grant select, insert, update, delete on public.products, public.cities to authenticated;
grant select, update on public.settings to authenticated;
grant select on public.order_events to authenticated;
revoke update on public.orders from authenticated;
revoke update (status) on public.orders from authenticated;
grant update (note) on public.orders to authenticated;
grant select on public.products, public.cities, public.settings to service_role;
grant insert, select on public.order_events to service_role;
revoke execute on function public.catalog(), public.place_order(text,text,text,text,text,text,text,jsonb,text), public.set_status(uuid,text,text), public.dashboard(integer), public.customers(text,integer), public.phone_history(text[]) from public, anon, authenticated;
grant execute on function public.catalog(), public.place_order(text,text,text,text,text,text,text,jsonb,text) to service_role;
grant execute on function public.set_status(uuid,text,text), public.dashboard(integer), public.customers(text,integer), public.phone_history(text[]) to authenticated;

-- Photos uploaded from the control panel
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 3145728, array['image/webp','image/jpeg']) on conflict (id) do nothing;
drop policy if exists "owner adds photos" on storage.objects;
drop policy if exists "owner sees photos" on storage.objects;
drop policy if exists "owner deletes photos" on storage.objects;
create policy "owner adds photos" on storage.objects for insert to authenticated with check (bucket_id = 'photos' and (select public.is_owner()));
create policy "owner sees photos" on storage.objects for select to authenticated using (bucket_id = 'photos' and (select public.is_owner()));
create policy "owner deletes photos" on storage.objects for delete to authenticated using (bucket_id = 'photos' and (select public.is_owner()));

-- Starting values: change them later in the control panel
update public.settings set data = '{"whatsapp": "212636401454", "wide_product": "w1"}'::jsonb || data;
-- Only into an empty table, so a sample you removed never comes back.
insert into public.products (id, category, name_ar, name_fr, desc_ar, desc_fr, price, old_price, photos, facts, featured, position)
select * from (values
('w1', 0, 'ساعة ذهبية', 'Montre dorée', 'أسود وذهبي. تناسب البدلة كما تناسب القميص.', 'Noir et doré. Elle va avec un costume comme avec une chemise.', 650, null::integer, '["img/w1.webp","img/w1-a.webp","img/wrist1.webp","img/w1-b.webp","img/wrist2.webp"]'::jsonb, '[["اللون","Couleur","ذهبي وأسود","Doré et noir"],["الميناء","Cadran","أسود، بلا أرقام","Noir, sans chiffres"],["السوار","Bracelet","جلد أسود","Cuir noir"]]'::jsonb, false, 1),
('w2', 0, 'ساعة زرقاء', 'Montre bleue', 'ميناء أزرق يلفت النظر، وسوار معدني لكل يوم.', 'Un cadran bleu qui se remarque, un bracelet en métal pour tous les jours.', 890, null, '["img/w2.webp","img/w2-a.webp","img/w2-b.webp"]'::jsonb, '[["اللون","Couleur","فضي وأزرق","Argenté et bleu"],["الميناء","Cadran","أزرق، بلا أرقام","Bleu, sans chiffres"],["السوار","Bracelet","معدني فضي","Métal argenté"]]'::jsonb, true, 2),
('w3', 0, 'ساعة بيضاء', 'Montre blanche', 'ميناء أبيض واضح وحزام بنّي. بسيطة وتناسب كل شيء.', 'Cadran blanc très lisible et bracelet marron. Simple, elle va avec tout.', 470, 580, '["img/w3.webp","img/w3-a.webp","img/w3-b.webp"]'::jsonb, '[["اللون","Couleur","فضي وأبيض","Argenté et blanc"],["الميناء","Cadran","أبيض، بلا أرقام","Blanc, sans chiffres"],["السوار","Bracelet","جلد بنّي","Cuir marron"]]'::jsonb, true, 3),
('w4', 0, 'ساعة سوداء', 'Montre noire', 'ساعة رياضية بإطار مرقّم وعلامات كبيرة سهلة القراءة.', 'Une montre sport, avec une lunette graduée et de grands repères faciles à lire.', 590, 720, '["img/w4.webp","img/w4-a.webp","img/w4-b.webp"]'::jsonb, '[["اللون","Couleur","أسود وفضي","Noir et argenté"],["الميناء","Cadran","أسود بعلامات بيضاء","Noir à repères blancs"],["السوار","Bracelet","أسود رياضي","Noir, style sport"]]'::jsonb, true, 4),
('g1', 1, 'نظارة شمسية سوداء', 'Lunettes noires', 'إطار مربع أسود وعدسات داكنة. تناسب أغلب الوجوه.', 'Monture carrée noire et verres foncés. Elle va à la plupart des visages.', 240, null, '["img/g1.webp","img/g1-a.webp","img/g1-b.webp"]'::jsonb, '[["اللون","Couleur","أسود","Noir"],["الشكل","Forme","مربع","Carrée"],["العدسات","Verres","رمادية داكنة","Gris foncé"]]'::jsonb, true, 5),
('g2', 1, 'نظارة شمسية ذهبية', 'Lunettes dorées', 'إطار ذهبي رفيع وعدسات بنّية متدرّجة.', 'Fine monture dorée et verres marron dégradés.', 240, 320, '["img/g2.webp","img/g2-a.webp","img/g2-b.webp"]'::jsonb, '[["اللون","Couleur","ذهبي","Doré"],["الشكل","Forme","قطرة","Goutte"],["العدسات","Verres","بنّية متدرّجة","Marron dégradé"]]'::jsonb, false, 6),
('g3', 1, 'نظارة شمسية خضراء', 'Lunettes vertes', 'إطار دائري ذهبي وعدسات خضراء. كلاسيكية وخفيفة الشكل.', 'Monture ronde dorée et verres verts. Une forme classique et légère.', 260, null, '["img/g3.webp","img/g3-a.webp","img/g3-b.webp"]'::jsonb, '[["اللون","Couleur","ذهبي وأخضر","Doré et vert"],["الشكل","Forme","دائري","Ronde"],["العدسات","Verres","خضراء","Verts"]]'::jsonb, true, 7),
('x1', 2, 'محفظة جلدية', 'Portefeuille', 'محفظة بنّية تُطوى، بخياطة ظاهرة على الحواف.', 'Un portefeuille marron pliable, avec des coutures visibles.', 280, null, '["img/x1.webp","img/x1-a.webp","img/x1-b.webp"]'::jsonb, '[["اللون","Couleur","بنّي","Marron"],["الخامة","Matière","جلد","Cuir"],["الشكل","Forme","قابلة للطي","Pliable"]]'::jsonb, false, 8),
('x3', 2, 'حافظة بطاقات', 'Porte-cartes', 'رفيعة وتبقى في الجيب الأمامي، للبطاقات التي تستعملها كل يوم.', 'Fin, il tient dans la poche avant pour vos cartes de tous les jours.', 190, null, '["img/x3.webp","img/x3-b.webp","img/x3-a.webp"]'::jsonb, '[["اللون","Couleur","أسود","Noir"],["الخامة","Matière","جلد","Cuir"],["الشكل","Forme","مسطّحة","Plat"]]'::jsonb, true, 9),
('x2', 3, 'سوار فضي', 'Bracelet argenté', 'سلسلة فضية عريضة. يكفي وحده، ويليق بجانب الساعة.', 'Une chaîne argentée large. Seul ou à côté d’une montre.', 180, null, '["img/x2.webp","img/x2-a.webp","img/x2-b.webp"]'::jsonb, '[["اللون","Couleur","فضي","Argenté"],["الشكل","Forme","سلسلة","Chaîne"],["الإغلاق","Fermeture","بقفل","Fermoir"]]'::jsonb, false, 10),
('x4', 3, 'سوار أسود', 'Bracelet noir', 'حبّات سوداء لامعة. هادئ ويناسب كل الألوان.', 'Des perles noires brillantes. Discret, il va avec toutes les couleurs.', 120, null, '["img/x4.webp","img/x4-a.webp","img/c4.webp"]'::jsonb, '[["اللون","Couleur","أسود","Noir"],["الشكل","Forme","حبّات","Perles"]]'::jsonb, true, 11)
) v where not exists (select 1 from public.products);

insert into public.cities (name_ar, name_fr, position)
select * from (values
('الدار البيضاء', 'Casablanca', 1),
('الرباط', 'Rabat', 2),
('سلا', 'Salé', 3),
('مراكش', 'Marrakech', 4),
('فاس', 'Fès', 5),
('طنجة', 'Tanger', 6),
('أكادير', 'Agadir', 7),
('مكناس', 'Meknès', 8),
('وجدة', 'Oujda', 9),
('القنيطرة', 'Kénitra', 10),
('تطوان', 'Tétouan', 11)
) v where not exists (select 1 from public.cities);
