-- RAM BEAUTÉ: customers can follow their order. Run after 4-orders.sql. Safe to run again.
alter table public.order_events add column if not exists place text check (char_length(place) between 1 and 80);

-- Called only by the website's server. Needs both the order number and its phone; gives no name, phone or address.
create or replace function public.track_order(p_reference text, p_phone text) returns jsonb
language sql stable security invoker set search_path = '' as $$
select jsonb_build_object('reference', o.reference, 'status', o.status, 'city', o.city, 'total', o.total, 'fee', o.fee,
  'items', (select jsonb_agg(jsonb_build_object('name', jsonb_build_array(i.v->>'name_ar', i.v->>'name_fr'), 'quantity', i.v->'quantity', 'photo', i.v->>'photo') order by i.n)
     from jsonb_array_elements(o.items) with ordinality as i(v, n)),
  'events', (select coalesce(jsonb_agg(jsonb_build_object('at', e.at, 'status', e.status, 'place', e.place) order by e.at, e.id), '[]') from public.order_events e where e.order_id = o.id))
from public.orders o where o.reference = p_reference and o.phone = p_phone
$$;

-- The owner says where a parcel has reached. Empty text removes the last place.
create or replace function public.set_place(p_id uuid, p_place text) returns void
language plpgsql security definer set search_path = '' as $$
declare s text;
begin
  if not public.is_owner() then raise exception 'not_allowed' using errcode = '42501'; end if;
  select status into s from public.orders where id = p_id for update;
  if s is distinct from 'shipped' then raise exception 'changed'; end if;
  if trim(coalesce(p_place, '')) = '' then
    delete from public.order_events where id = (select max(id) from public.order_events where order_id = p_id and place is not null);
  else
    insert into public.order_events (order_id, status, place) values (p_id, 'shipped', left(trim(p_place), 80));
  end if;
end $$;
revoke execute on function public.track_order(text,text), public.set_place(uuid,text) from public, anon, authenticated;
grant execute on function public.track_order(text,text) to service_role;
grant execute on function public.set_place(uuid,text) to authenticated;
