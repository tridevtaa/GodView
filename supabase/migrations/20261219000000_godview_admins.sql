-- Godview admins: the people who run Godview itself. They see every school
-- and can add, edit, archive and (when empty) delete schools from /admin.
--
-- Who is one lives in godview_admins, added by hand (no app screen adds
-- them). Nothing here reads a school's data: the functions below only touch
-- the schools table, owners and sessions, plus counts for the list.
--
-- Archived schools are hidden from their staff's school list (the app
-- filters on archived_at); their data stays and archiving can be undone.

create table public.godview_admins (
  email text primary key check (email = lower(email)),
  added_at timestamptz not null default now()
);
alter table public.godview_admins enable row level security;
-- No policies: only the functions below read it.

alter table public.schools add column archived_at timestamptz;

create function public.is_godview_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.godview_admins a where a.email = public.current_email())
$$;
revoke execute on function public.is_godview_admin() from public, anon;
grant execute on function public.is_godview_admin() to authenticated;

-- Logos: Godview admins may upload a school's logo too.
create or replace function public.is_owner_folder(object_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_godview_admin() or exists (
    select 1 from public.school_members m
    where m.school_id::text = split_part(object_name, '/', 1)
      and m.email = public.current_email()
      and m.role = 'owner'
  )
$$;

create function public.godview_admin_check() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_godview_admin() then
    raise exception 'Only Godview admins can do this' using errcode = '42501';
  end if;
end
$$;
revoke execute on function public.godview_admin_check() from public, anon, authenticated;

-- ------------------------------------------------------------- the list ---

create function public.admin_schools()
returns table (
  id uuid, name text, short_name text, slug text, logo_path text, plan text, join_code text,
  city text, created_at timestamptz, archived_at timestamptz,
  owners text[], staff bigint, students bigint, payments bigint, session text
)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  return query
  select s.id, s.name, s.short_name, s.slug, s.logo_path, s.plan, s.join_code, s.city, s.created_at, s.archived_at,
    coalesce((select array_agg(m.email order by m.email) from public.school_members m where m.school_id = s.id and m.role = 'owner'), '{}'),
    (select count(*) from public.school_members m where m.school_id = s.id),
    -- Active students in the latest session
    (select count(*) from public.student_enrolments e
      where e.school_id = s.id and e.status = 'active'
        and e.session_id = (select a.id from public.academic_sessions a where a.school_id = s.id order by a.starts_on desc limit 1)),
    (select count(*) from public.fee_payments p where p.school_id = s.id),
    (select a.name from public.academic_sessions a where a.school_id = s.id order by a.starts_on desc limit 1)
  from public.schools s
  order by s.archived_at is not null, s.created_at;
end
$$;

-- ---------------------------------------------------------------- adding ---

-- A new school with its first owner and session. The schools triggers add
-- the classes, fee plans, fee template and join code.
create function public.admin_create_school(
  p_name text, p_short_name text, p_slug text, p_owner_email text,
  p_session text, p_starts_on date, p_ends_on date, p_plan text default 'free'
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  sid uuid;
  owner text := lower(trim(p_owner_email));
begin
  perform public.godview_admin_check();
  if owner !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Enter the owner''s email' using errcode = '22023';
  end if;
  insert into public.schools (name, short_name, slug, plan)
  values (trim(p_name), nullif(trim(p_short_name), ''), lower(trim(p_slug)), coalesce(p_plan, 'free'))
  returning id into sid;
  insert into public.school_members (school_id, email, role, added_by)
  values (sid, owner, 'owner', public.current_email());
  insert into public.academic_sessions (school_id, name, starts_on, ends_on)
  values (sid, trim(p_session), p_starts_on, p_ends_on);
  return sid;
end
$$;

-- --------------------------------------------------------------- editing ---

create function public.admin_update_school(p_school uuid, p_name text, p_short_name text, p_slug text, p_plan text)
returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  update public.schools set
    name = trim(p_name),
    short_name = nullif(trim(p_short_name), ''),
    slug = lower(trim(p_slug)),
    plan = p_plan
  where id = p_school;
  if not found then raise exception 'School not found' using errcode = 'P0002'; end if;
end
$$;

create function public.admin_set_logo(p_school uuid, p_logo_path text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  update public.schools set logo_path = p_logo_path where id = p_school;
end
$$;

create function public.admin_add_owner(p_school uuid, p_email text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  e text := lower(trim(p_email));
begin
  perform public.godview_admin_check();
  if e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Enter an email' using errcode = '22023';
  end if;
  -- Already on the staff: make them an owner; otherwise add them as one.
  update public.school_members set role = 'owner' where school_id = p_school and email = e;
  if not found then
    insert into public.school_members (school_id, email, role, added_by) values (p_school, e, 'owner', public.current_email());
  end if;
end
$$;

-- The owner leaves the school entirely (as removing staff does). A school
-- keeps at least one owner.
create function public.admin_remove_owner(p_school uuid, p_email text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  if (select count(*) from public.school_members where school_id = p_school and role = 'owner') <= 1 then
    raise exception 'A school needs at least one owner' using errcode = '23514';
  end if;
  delete from public.school_members where school_id = p_school and email = lower(trim(p_email)) and role = 'owner';
end
$$;

-- ------------------------------------------------------------- removing ---

create function public.admin_archive_school(p_school uuid, p_archived boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  update public.schools set archived_at = case when p_archived then now() end where id = p_school;
end
$$;

-- Deleting removes everything of the school, so it's only for schools with
-- no students and no payments (a mistake or a test), and the slug must be
-- typed to confirm. Schools in use are archived instead.
create function public.admin_delete_school(p_school uuid, p_confirm_slug text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  s public.schools;
begin
  perform public.godview_admin_check();
  select * into s from public.schools where id = p_school;
  if not found then raise exception 'School not found' using errcode = 'P0002'; end if;
  if s.slug <> lower(trim(p_confirm_slug)) then
    raise exception 'Type the school''s web name to confirm' using errcode = '22023';
  end if;
  if exists (select 1 from public.students where school_id = p_school)
     or exists (select 1 from public.fee_payments where school_id = p_school) then
    raise exception 'This school has students or payments. Archive it instead.' using errcode = '23503';
  end if;
  delete from public.schools where id = p_school;
end
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'admin_schools()',
    'admin_create_school(text, text, text, text, text, date, date, text)',
    'admin_update_school(uuid, text, text, text, text)',
    'admin_set_logo(uuid, text)',
    'admin_add_owner(uuid, text)',
    'admin_remove_owner(uuid, text)',
    'admin_archive_school(uuid, boolean)',
    'admin_delete_school(uuid, text)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end
$$;
