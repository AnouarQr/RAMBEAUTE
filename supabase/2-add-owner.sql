-- First create the person in Supabase > Authentication > Users > Add user.
-- Then put the same email here and press Run. It must answer with one row.
insert into public.owners (user_id)
select id from auth.users where email = lower('OWNER@EXAMPLE.COM')
on conflict do nothing
returning user_id;
