-- RAM BEAUTÉ: lets the owner write an order taken by phone or WhatsApp, and correct one before confirming it.
-- Run after 3-admin.sql. Safe to run again.
create or replace function public.save_order(
  p_id uuid, p_key text, p_lang text, p_name text, p_phone text, p_city text, p_address text, p_items jsonb, p_fee integer
) returns uuid language plpgsql security definer set search_path = '' as $$
declare o public.orders; list jsonb; asked integer; subtotal bigint; ref text; abc constant text := '23456789ABCDEFGHJKMNPQRSTVWXYZ';
begin
  if not public.is_owner() then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_id is null then
    perform pg_advisory_xact_lock(hashtext(p_key));
    select * into o from public.orders where request_key = p_key;
    if found then return o.id; end if;
  else
    select * into o from public.orders where id = p_id for update;
    if not found or o.status <> 'new' then raise exception 'changed'; end if;
  end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 or char_length(trim(coalesce(p_city, ''))) < 2 or p_fee < 0 or p_fee > 100000 then raise exception 'invalid'; end if;
  select count(*) into asked from jsonb_to_recordset(p_items) as i(id text, quantity integer, price integer);
  -- A product that was deleted or hidden since may stay in an order that already has it.
  select jsonb_agg(jsonb_build_object('id', i.v->>'id', 'name_ar', coalesce(p.name_ar, w.v->>'name_ar'), 'name_fr', coalesce(p.name_fr, w.v->>'name_fr'),
           'price', (i.v->>'price')::integer, 'quantity', (i.v->>'quantity')::integer, 'photo', coalesce(p.photos->>0, w.v->>'photo')) order by i.n),
         sum((i.v->>'price')::bigint * (i.v->>'quantity')::integer)
    into list, subtotal
    from jsonb_array_elements(p_items) with ordinality as i(v, n)
    left join public.products p on p.id = i.v->>'id'
    left join lateral (select e.v from jsonb_array_elements(coalesce(o.items, '[]')) as e(v) where e.v->>'id' = i.v->>'id' limit 1) w on true
    where (p.id is not null or w.v is not null) and (i.v->>'quantity')::integer between 1 and 99 and (i.v->>'price')::integer between 0 and 1000000;
  if asked not between 1 and 30 or list is null or jsonb_array_length(list) <> asked or subtotal + coalesce(p_fee, 0) not between 1 and 100000000 then raise exception 'invalid'; end if;
  if p_id is not null then
    update public.orders set lang = p_lang, customer_name = trim(p_name), phone = p_phone, city = trim(p_city), address = trim(p_address),
      items = list, fee = p_fee, total = subtotal + coalesce(p_fee, 0) where id = p_id;
    return p_id;
  end if;
  loop
    select 'RL-' || string_agg(substr(abc, 1 + floor(random() * 30)::integer, 1), '') into ref from generate_series(1, 6);
    exit when not exists (select 1 from public.orders where reference = ref);
  end loop;
  insert into public.orders (reference, request_key, lang, customer_name, phone, city, address, items, fee, total, ip_hash)
  values (ref, p_key, p_lang, trim(p_name), p_phone, trim(p_city), trim(p_address), list, p_fee, subtotal + coalesce(p_fee, 0), 'panel') returning * into o;
  insert into public.order_events (order_id, status) values (o.id, 'new');
  return o.id;
end $$;
revoke execute on function public.save_order(uuid,text,text,text,text,text,text,jsonb,integer) from public, anon, authenticated;
grant execute on function public.save_order(uuid,text,text,text,text,text,text,jsonb,integer) to authenticated;
