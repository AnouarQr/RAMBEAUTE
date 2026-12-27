-- RAM BEAUTÉ: customer reviews, and a warning for phone numbers that did not accept their parcel.
-- Run after 5-tracking.sql. Safe to run again. If you ever run 3 or 5 again, run this one after them.
create table if not exists public.reviews (
  id bigint generated always as identity primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id text not null,
  rating smallint not null check (rating between 1 and 5),
  name text not null check (char_length(name) between 2 and 30),
  body text not null default '' check (char_length(body) <= 500),
  status text not null default 'pending' check (status in ('pending','shown','hidden')),
  created_at timestamptz not null default now(),
  unique (order_id, product_id)
);
create index if not exists reviews_product on public.reviews (product_id, created_at desc) where status = 'shown';
create index if not exists reviews_status on public.reviews (status, created_at desc);
alter table public.reviews enable row level security;
drop policy if exists "owner manages reviews" on public.reviews;
create policy "owner manages reviews" on public.reviews for all to authenticated using ((select public.is_owner())) with check ((select public.is_owner()));
revoke all on public.reviews from anon, authenticated;
-- The owner shows, hides or deletes a review, but cannot write one or change its words or stars.
grant select, delete on public.reviews to authenticated;
grant update (status) on public.reviews to authenticated;
grant select, insert on public.reviews to service_role;

-- Only for a delivered order that holds this product, with the order number and its phone. Once per product.
create or replace function public.add_review(p_reference text, p_phone text, p_product text, p_rating integer, p_name text, p_body text) returns text
language plpgsql security invoker set search_path = '' as $$
declare o public.orders;
begin
  select * into o from public.orders where reference = p_reference and phone = p_phone;
  if not found or not exists (select 1 from jsonb_array_elements(o.items) e(v) where e.v->>'id' = p_product) then return 'not_found'; end if;
  if o.status <> 'delivered' then return 'not_delivered'; end if;
  insert into public.reviews (order_id, product_id, rating, name, body) values (o.id, p_product, p_rating, p_name, p_body) on conflict do nothing;
  return case when found then 'saved' else 'already' end;
end $$;
create or replace function public.product_reviews(p_product text) returns jsonb
language sql stable security invoker set search_path = '' as $$
select coalesce(jsonb_agg(jsonb_build_object('name', name, 'rating', rating, 'body', body, 'at', created_at::date) order by created_at desc), '[]')
from (select * from public.reviews where product_id = p_product and status = 'shown' order by created_at desc limit 30) r
$$;

-- As before, with each product's average and number of reviews
create or replace function public.catalog() returns jsonb
language sql stable security invoker set search_path = '' as $$
with r as (select product_id, round(avg(rating), 1) a, count(*) n from public.reviews where status = 'shown' group by product_id)
select jsonb_build_object(
  'products', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'category', category, 'name', jsonb_build_array(name_ar, name_fr),
     'desc', jsonb_build_array(desc_ar, desc_fr), 'price', price, 'old', old_price, 'max', least(coalesce(stock, 10), 10),
     'photos', photos, 'facts', facts, 'featured', featured, 'rating', case when r.n > 0 then jsonb_build_array(r.a, r.n) end) order by position, created_at)
     from public.products p left join r on r.product_id = p.id where active), '[]'),
  'cities', coalesce((select jsonb_agg(jsonb_build_array(name_ar, name_fr, fee) order by position, id) from public.cities where active), '[]'),
  'settings', (select data from public.settings))
$$;
create or replace function public.track_order(p_reference text, p_phone text) returns jsonb
language sql stable security invoker set search_path = '' as $$
select jsonb_build_object('reference', o.reference, 'status', o.status, 'city', o.city, 'total', o.total, 'fee', o.fee,
  'items', (select jsonb_agg(jsonb_build_object('id', i.v->>'id', 'name', jsonb_build_array(i.v->>'name_ar', i.v->>'name_fr'), 'quantity', i.v->'quantity', 'photo', i.v->>'photo',
       'reviewed', exists (select 1 from public.reviews w where w.order_id = o.id and w.product_id = i.v->>'id')) order by i.n)
     from jsonb_array_elements(o.items) with ordinality as i(v, n)),
  'events', (select coalesce(jsonb_agg(jsonb_build_object('at', e.at, 'status', e.status, 'place', e.place) order by e.at, e.id), '[]') from public.order_events e where e.order_id = o.id))
from public.orders o where o.reference = p_reference and o.phone = p_phone
$$;

-- "refused": left for delivery, never delivered, then cancelled
create or replace function public.phone_history(p_phones text[]) returns jsonb
language sql stable security invoker set search_path = '' as $$
select coalesce(jsonb_object_agg(phone, h), '{}') from (select phone, jsonb_build_object('orders', count(*), 'delivered', count(*) filter (where status = 'delivered'), 'cancelled', count(*) filter (where status = 'cancelled'),
    'refused', count(*) filter (where status = 'cancelled' and exists (select 1 from public.order_events e where e.order_id = o.id and e.status = 'shipped') and not exists (select 1 from public.order_events e where e.order_id = o.id and e.status = 'delivered'))) h
  from public.orders o where phone = any(p_phones) group by phone) x
$$;
create or replace function public.customers(p_find text, p_limit integer) returns jsonb
language sql stable security invoker set search_path = '' as $$
select coalesce(jsonb_agg(to_jsonb(x) || jsonb_build_object('refused', (select count(*) from public.orders o where x.cancelled > 0 and o.phone = x.phone and o.status = 'cancelled'
    and exists (select 1 from public.order_events e where e.order_id = o.id and e.status = 'shipped') and not exists (select 1 from public.order_events e where e.order_id = o.id and e.status = 'delivered'))) order by x.last desc), '[]') from (
  select phone, (array_agg(customer_name order by created_at desc))[1] as name, (array_agg(city order by created_at desc))[1] as city,
    count(*) as orders, count(*) filter (where status = 'delivered') as delivered, count(*) filter (where status = 'cancelled') as cancelled,
    coalesce(sum(total) filter (where status = 'delivered'), 0) as spent, max(created_at) as last
  from public.orders where p_find = '' or phone like '%' || p_find || '%' or customer_name ilike '%' || p_find || '%'
  group by phone order by max(created_at) desc limit least(p_limit, 1000)) x
$$;
revoke execute on function public.add_review(text,text,text,integer,text,text), public.product_reviews(text) from public, anon, authenticated;
grant execute on function public.add_review(text,text,text,integer,text,text), public.product_reviews(text) to service_role;
