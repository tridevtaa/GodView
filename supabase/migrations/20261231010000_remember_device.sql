-- Two-step login: the code once on each device, then the device is
-- remembered, also after signing out (Google sign-in is still needed).
--
-- After the code, trust_device() gives the device a random key; only its
-- hash is kept here. The next sign-in on that device shows the key
-- (use_trusted_device), and that one session then counts as two-step in
-- current_email(). A device belongs to the authenticator it was confirmed
-- with: removing that (a lost phone) forgets every device, and so does
-- "Sign out of all devices" (forget_devices).

create table public.trusted_devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  factor_id uuid not null,
  key_hash text not null unique,
  created_at timestamptz not null default now(),
  used_at timestamptz not null default now()
);
create index trusted_devices_user on public.trusted_devices (user_id);

create table public.trusted_sessions (
  session_id uuid primary key,
  device_id uuid not null references public.trusted_devices (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index trusted_sessions_device on public.trusted_sessions (device_id);

-- Only the functions below touch these.
alter table public.trusted_devices enable row level security;
alter table public.trusted_sessions enable row level security;
revoke all on public.trusted_devices, public.trusted_sessions from public, anon, authenticated;

create or replace function public.current_email()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select lower(u.email)
  from auth.users u
  where u.id = auth.uid()
    and u.email_confirmed_at is not null
    and (
      coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
      or not exists (select 1 from auth.mfa_factors f where f.user_id = u.id and f.status = 'verified')
      or exists (
        select 1
        from public.trusted_sessions s
        join public.trusted_devices d on d.id = s.device_id and d.user_id = u.id
        join auth.mfa_factors f on f.id = d.factor_id and f.user_id = u.id and f.status = 'verified'
        where s.session_id = nullif(auth.jwt() ->> 'session_id', '')::uuid
      )
    )
$$;

-- Remembers this device: only from a session where the code was typed.
create function public.trust_device()
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_factor uuid;
  v_key text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  if v_user is null or coalesce(auth.jwt() ->> 'aal', 'aal1') <> 'aal2' then
    raise exception 'Type the code first.' using errcode = '42501';
  end if;
  select f.id into v_factor
  from auth.mfa_factors f
  where f.user_id = v_user and f.status = 'verified'
  order by f.created_at desc
  limit 1;
  if v_factor is null then
    raise exception 'Two-step login is not set up.' using errcode = '42501';
  end if;
  insert into public.trusted_devices (user_id, factor_id, key_hash)
  values (v_user, v_factor, encode(sha256(convert_to(v_key, 'UTF8')), 'hex'));
  -- The 20 used last are kept.
  delete from public.trusted_devices d
  where d.user_id = v_user
    and d.id not in (select k.id from public.trusted_devices k where k.user_id = v_user order by k.used_at desc, k.created_at desc limit 20);
  return v_key;
end
$$;

-- The device's key, after Google sign-in: true if this session now counts
-- as two-step, false if the code is needed.
create function public.use_trusted_device(p_key text)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_session uuid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
  v_device uuid;
begin
  if v_user is null or v_session is null or length(coalesce(p_key, '')) <> 64 then
    return false;
  end if;
  update public.trusted_devices d
  set used_at = now()
  where d.key_hash = encode(sha256(convert_to(p_key, 'UTF8')), 'hex')
    and d.user_id = v_user
    and exists (select 1 from auth.mfa_factors f where f.id = d.factor_id and f.user_id = v_user and f.status = 'verified')
  returning d.id into v_device;
  if v_device is null then
    return false;
  end if;
  -- Sessions this device has since signed out of.
  delete from public.trusted_sessions s
  where s.device_id = v_device and s.session_id <> v_session
    and not exists (select 1 from auth.sessions a where a.id = s.session_id);
  insert into public.trusted_sessions (session_id, device_id)
  values (v_session, v_device)
  on conflict (session_id) do update set device_id = excluded.device_id;
  return true;
end
$$;

-- Every device asks for the code again.
create function public.forget_devices()
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if public.current_email() is null then
    raise exception 'Sign in again first.' using errcode = '42501';
  end if;
  delete from public.trusted_devices where user_id = auth.uid();
end
$$;

revoke execute on function public.trust_device(), public.use_trusted_device(text), public.forget_devices() from public, anon;
grant execute on function public.trust_device(), public.use_trusted_device(text), public.forget_devices() to authenticated;
