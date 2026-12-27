-- RAM LUXE: orders and owners. Paste into Supabase > SQL Editor and press Run. Safe to run again.
create table if not exists public.owners (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  reference text not null unique,
  request_key text not null unique,
  created_at timestamptz not null default now(),
  status text not null default 'new' check (status in ('new','confirmed','shipped','delivered','cancelled')),
  lang text not null check (lang in ('ar','fr')),
  customer_name text not null check (char_length(customer_name) <= 80),
  phone text not null check (phone ~ '^0[5-7][0-9]{8}$'),
  city text not null check (char_length(city) <= 60),
  address text not null check (char_length(address) <= 200),
  items jsonb not null check (jsonb_typeof(items) = 'array'),
  total integer not null check (total > 0),
  ip_hash text not null
);
create index if not exists orders_created on public.orders (created_at desc);
create index if not exists orders_status on public.orders (status, created_at desc);
create index if not exists orders_ip on public.orders (ip_hash, created_at);
create index if not exists orders_phone on public.orders (phone, created_at);

create or replace function public.is_owner() returns boolean
language sql stable security definer set search_path = '' as
$$ select exists (select 1 from public.owners where user_id = (select auth.uid())) $$;

-- Called only by the website's server. The same request key always gives the same order.
create or replace function public.create_order(
  p_key text, p_reference text, p_lang text, p_name text, p_phone text,
  p_city text, p_address text, p_items jsonb, p_total integer, p_ip_hash text
) returns jsonb language plpgsql security invoker set search_path = '' as $$
declare o public.orders;
begin
  perform pg_advisory_xact_lock(hashtext(p_key));
  select * into o from public.orders where request_key = p_key;
  if found then
    return jsonb_build_object('reference', o.reference, 'total', o.total, 'created', false);
  end if;
  if (select count(*) from public.orders where ip_hash = p_ip_hash and created_at > now() - interval '1 hour') >= 20
  or (select count(*) from public.orders where phone = p_phone and created_at > now() - interval '1 hour') >= 5 then
    raise exception 'rate_limited';
  end if;
  insert into public.orders (reference, request_key, lang, customer_name, phone, city, address, items, total, ip_hash)
  values (p_reference, p_key, p_lang, p_name, p_phone, p_city, p_address, p_items, p_total, p_ip_hash)
  returning * into o;
  return jsonb_build_object('reference', o.reference, 'total', o.total, 'created', true);
end $$;

create or replace function public.order_counts() returns jsonb
language sql stable security invoker set search_path = '' as
$$ select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.orders group by status) c $$;

alter table public.owners enable row level security;
alter table public.orders enable row level security;
drop policy if exists "owner reads orders" on public.orders;
drop policy if exists "owner updates orders" on public.orders;
drop policy if exists "owner deletes orders" on public.orders;
create policy "owner reads orders" on public.orders for select to authenticated using ((select public.is_owner()));
create policy "owner updates orders" on public.orders for update to authenticated using ((select public.is_owner())) with check ((select public.is_owner()));
create policy "owner deletes orders" on public.orders for delete to authenticated using ((select public.is_owner()));

revoke all on public.owners, public.orders from anon, authenticated;
grant select, delete on public.orders to authenticated;
grant update (status) on public.orders to authenticated;
grant select, insert on public.orders to service_role;
revoke execute on function public.is_owner(), public.order_counts(), public.create_order(text,text,text,text,text,text,text,jsonb,integer,text) from public, anon, authenticated;
grant execute on function public.is_owner(), public.order_counts() to authenticated;
grant execute on function public.create_order(text,text,text,text,text,text,text,jsonb,integer,text) to service_role;
