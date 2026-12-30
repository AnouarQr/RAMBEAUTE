-- Keep beauty and electrical appliances, remove watches and accessories.
-- Order items are snapshots, so historical orders remain unchanged.
-- Run after 8-together.sql. Safe to run again.
do $$ begin
  update public.settings
  set data = data - 'wide_photo' - 'wide_ar' - 'wide_fr'
  where data->>'wide_photo' in ('img/wide.webp', '/img/wide.webp');

  if exists (
    select 1 from pg_constraint
    where conrelid = 'public.products'::regclass
      and conname = 'products_category_check'
      and pg_get_constraintdef(oid) ~ 'category.*5'
  ) then return; end if;

  update public.settings
  set data = (data - 'wide_photo' - 'wide_ar' - 'wide_fr')
    || '{"wide_product": "s1"}'::jsonb
  where data->>'wide_product' in (
    select id from public.products where category between 5 and 8
  );

  update public.settings
  set data = jsonb_set(data, '{cats}', (
    select coalesce(jsonb_agg(category order by new_position), '[]'::jsonb)
    from (
      select value as category, ordinality as new_position
      from jsonb_array_elements(data->'cats') with ordinality
      where ordinality <= 5
      union all
      select value, 6
      from jsonb_array_elements(data->'cats') with ordinality
      where ordinality = 10
    ) mapped
  ), true)
  where jsonb_typeof(data->'cats') = 'array';

  delete from public.products where category between 5 and 8;

  update public.products
  set category = 5, position = position + 25
  where category = 9;

  alter table public.products drop constraint if exists products_category_check;
  alter table public.products
    add constraint products_category_check check (category between 0 and 5);
end $$;
