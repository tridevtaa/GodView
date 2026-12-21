-- The daily reminders (pg_cron) and payment-cancel alerts (a trigger) now
-- prove to the push-message function that they come from the database, with
-- a secret header. Before, they used the public key, so anyone could ask
-- for those pushes too. The secret lives in Vault as 'push_secret' (and as
-- the function's PUSH_SECRET); it is set outside migrations, never in git.

create or replace function public.push_headers()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'Content-Type', 'application/json',
    'apikey', 'sb_publishable_3aU-A4OMVSTduMaDnEnJJA_j4PTeZOZ',
    'Authorization', 'Bearer sb_publishable_3aU-A4OMVSTduMaDnEnJJA_j4PTeZOZ',
    'x-push-secret', coalesce((select s.decrypted_secret from vault.decrypted_secrets s where s.name = 'push_secret'), '')
  )
$$;
revoke execute on function public.push_headers() from public, anon, authenticated;

create or replace function public.call_daily_push(p_slot text) returns void
language sql security definer set search_path = '' as $$
  select net.http_post(
    url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/push-message',
    headers := public.push_headers(),
    body := jsonb_build_object('slot', p_slot)
  );
$$;
revoke execute on function public.call_daily_push(text) from public, anon, authenticated;

create or replace function public.push_cancelled_payment() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(
    url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/push-message',
    headers := public.push_headers(),
    body := jsonb_build_object('cancel', new.id)
  );
  return null;
exception when others then
  -- A notification must never stop the cancel itself
  return null;
end
$$;
revoke execute on function public.push_cancelled_payment() from public, anon, authenticated;
