-- RAM BEAUTÉ: default WhatsApp, phone, Facebook, and Instagram in settings.
-- Safe to run again: only fills keys that are currently empty or missing.
update public.settings
set data = jsonb_strip_nulls(
  jsonb_build_object(
    'whatsapp', coalesce(nullif(data->>'whatsapp', ''), '212672142951'),
    'phone', coalesce(nullif(data->>'phone', ''), '0672142951'),
    'facebook', coalesce(nullif(data->>'facebook', ''), 'https://www.facebook.com/share/1E1AqVqTxA/'),
    'instagram', coalesce(nullif(data->>'instagram', ''), 'ram_beaute')
  )
) || data
where one = true;
