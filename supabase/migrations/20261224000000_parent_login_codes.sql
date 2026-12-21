-- Parent app login codes.
--
-- Until now a parent's first sign-in used a starting password made of their
-- child's first name and birth year (like ishita2016). Anyone who knows the
-- child could guess it in a few tries. Now the school sends each parent a
-- random code instead (8 letters and digits, like K7M2-Q9XP): it works once,
-- for 14 days, and the parent then chooses their own password as before.
--
-- Only a hash of each code is kept. One code per phone: a new one replaces
-- any unused code sent earlier.

create table public.parent_login_codes (
  phone text primary key,
  code_hash text not null,
  school_id uuid not null references public.schools (id) on delete cascade,
  created_by text,
  expires_at timestamptz not null
);
alter table public.parent_login_codes enable row level security;
revoke all on public.parent_login_codes from anon, authenticated;

-- 8 characters without look-alikes (no I, L, O, 0, 1): 31^8, about 850
-- billion codes, against 5 tries per 15 minutes.
create or replace function public.new_parent_code()
returns text
language sql
volatile
set search_path = ''
as $$
  select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + (get_byte(b.bytes, i) % 31), 1), '' order by i)
  from (select extensions.gen_random_bytes(8) as bytes) b, generate_series(0, 7) i
$$;
revoke execute on function public.new_parent_code() from public, anon, authenticated;

-- New codes for the parents of these students (or one of them, by phone),
-- for whoever can edit student details or is an admin. Returns each code
-- once, to send on WhatsApp; it can't be read back later.
create or replace function public.parent_login_codes(p_students uuid[], p_phone text default null)
returns table (phone text, names text[], students uuid[], code text)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  me text := public.current_email();
  r record;
  c text;
begin
  if me is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  for r in
    select g.phone as ph, min(g.school_id::text)::uuid as school, array_agg(distinct s.name) as kids, array_agg(distinct s.id) as ids
    from public.guardian_students gs
    join public.guardians g on g.id = gs.guardian_id
    join public.students s on s.id = gs.student_id
    where gs.student_id = any (p_students)
      and not gs.removed
      and (p_phone is null or g.phone = public.normalise_phone(p_phone))
      and (public.can_wide(s.school_id, 'students', 2) or public.is_school_admin(s.school_id))
    group by g.phone
  loop
    c := public.new_parent_code();
    insert into public.parent_login_codes as x (phone, code_hash, school_id, created_by, expires_at)
    values (r.ph, encode(extensions.digest(c, 'sha256'), 'hex'), r.school, me, now() + interval '14 days')
    on conflict (phone) do update
      set code_hash = excluded.code_hash, school_id = excluded.school_id,
          created_by = excluded.created_by, expires_at = excluded.expires_at;
    phone := r.ph;
    names := r.kids;
    students := r.ids;
    code := substr(c, 1, 4) || '-' || substr(c, 5, 4);
    return next;
  end loop;
end
$$;
revoke execute on function public.parent_login_codes(uuid[], text) from public, anon;
grant execute on function public.parent_login_codes(uuid[], text) to authenticated;

-- The check behind the parent-password-login function: the number must be a
-- linked parent's, with an unused code from the school that hasn't expired.
-- Still locks a number after 5 wrong tries in 15 minutes. A right code is
-- used up at once.
create or replace function public.parent_password_check(p_phone text, p_password text)
returns table (result text, phone text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  ph text := public.normalise_phone(p_phone);
  typed text := upper(regexp_replace(coalesce(p_password, ''), '[^A-Za-z0-9]', '', 'g'));
  matched boolean;
begin
  if ph is null then
    return query select 'wrong'::text, null::text;
    return;
  end if;
  if (select count(*) from public.parent_login_attempts a
      where a.phone = ph and not a.ok and a.at > now() - interval '15 minutes') >= 5 then
    return query select 'locked'::text, ph;
    return;
  end if;

  select exists (
    select 1
    from public.parent_login_codes c
    where c.phone = ph
      and c.expires_at > now()
      and length(typed) = 8
      and c.code_hash = encode(extensions.digest(typed, 'sha256'), 'hex')
      and exists (
        select 1
        from public.guardians g
        join public.guardian_students gs on gs.guardian_id = g.id and not gs.removed
        where g.phone = ph
      )
  ) into matched;

  if matched then
    delete from public.parent_login_codes c where c.phone = ph;
  end if;
  insert into public.parent_login_attempts (phone, ok) values (ph, matched);
  delete from public.parent_login_attempts where at < now() - interval '1 day';
  delete from public.parent_login_codes c where c.expires_at < now() - interval '1 day';
  return query select case when matched then 'ok' else 'wrong' end, ph;
end
$$;
revoke execute on function public.parent_password_check(text, text) from public, anon, authenticated;
grant execute on function public.parent_password_check(text, text) to service_role;
