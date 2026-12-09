-- An Accountant role: works on fees across the school. Out of the box they
-- collect and manage fees (Edit), see transport and student contact
-- details (View, to call parents about dues) and read the noticeboard;
-- admissions, certificates, staff, attendance, results and Goddess are off.
-- The owner can change any of it in App access, like the other roles.
--
-- Fees, transport, student details and notices already follow the
-- settings for any role that isn't a teacher (can_wide / schools_wide), so
-- this adds the role, its defaults, and a read of the student list, which
-- every fee screen is built on. Student records stay read-only.
--
-- (Compared as text: a new enum value can't be used in the transaction
-- that adds it.)

alter type public.member_role add value if not exists 'accountant';

-- Settings can be saved for accountants too.
do $$
declare c text;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.role_permissions'::regclass and contype = 'c'
      and pg_get_constraintdef(oid) like '%principal%' and pg_get_constraintdef(oid) not like '%area%'
  loop
    execute format('alter table public.role_permissions drop constraint %I', c);
  end loop;
end
$$;
alter table public.role_permissions add constraint role_permissions_role_check
  check (role::text in ('admin', 'principal', 'accountant', 'teacher'));

-- What each role starts with: 0 off, 1 view, 2 edit. Same as before for
-- the other roles.
create or replace function public.default_level(p_role text, p_area text) returns smallint
language sql immutable set search_path = '' as $$
  select (case
    when p_role in ('owner', 'admin') then 2
    when p_role = 'principal' then
      case p_area when 'notices' then 2 when 'assistant' then 2
        when 'admissions' then 1 when 'staff' then 1 when 'students' then 1 when 'attendance' then 1 when 'results' then 1
        else 0 end
    when p_role = 'accountant' then
      case p_area when 'fees' then 2
        when 'transport' then 1 when 'students' then 1 when 'notices' then 1
        else 0 end
    when p_role = 'teacher' then
      case p_area when 'attendance' then 2 when 'results' then 2 when 'notices' then 2 else 0 end
    else 0
  end)::smallint
$$;

create function public.is_accountant(school uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.school_members m
    where m.school_id = school and m.email = public.current_email() and m.role::text = 'accountant'
  )
$$;

revoke execute on function public.is_accountant(uuid) from public, anon;
grant execute on function public.is_accountant(uuid) to authenticated;

-- The student list (names, classes, status) and the staff list (names on
-- receipts and reports). Read only: no write rule lets an accountant in.
create policy "accountant reads students" on public.students
  for select to authenticated using (school_id in (select m.school_id from public.school_members m where m.email = public.current_email() and m.role::text = 'accountant'));
create policy "accountant reads enrolments" on public.student_enrolments
  for select to authenticated using (school_id in (select m.school_id from public.school_members m where m.email = public.current_email() and m.role::text = 'accountant'));
create policy "accountant reads the staff list" on public.school_members
  for select to authenticated using (public.is_accountant(school_id));

-- The fast student list, for accountants too (contact details only with
-- Student details on, as for everyone).
CREATE OR REPLACE FUNCTION public.session_students(session uuid)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not (public.is_session_admin(session) or exists (
    select 1 from public.academic_sessions a where a.id = session and (public.is_principal(a.school_id) or public.is_accountant(a.school_id))
  )) then
    return;
  end if;
  return query
    select jsonb_build_object(
      'class', e.class,
      'section', e.section,
      'stream', e.stream,
      'roll_no', e.roll_no,
      'status', e.status,
      'student', to_jsonb(s) || jsonb_build_object('private', case when s.school_id in (select public.schools_wide('students', 1)) then to_jsonb(p) end)
    )
    from public.student_enrolments e
    join public.students s on s.id = e.student_id
    left join public.student_private p on p.student_id = s.id
    where e.session_id = session
    order by e.student_id;
end
$function$;

-- A new accountant's staff record says Accountant when they gave no title.
create or replace function public.member_to_employee() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  emp uuid;
  mobile text := right(regexp_replace(coalesce(new.phone, ''), '\D', '', 'g'), 10);
  placeholder text := split_part(new.email, '@', 1);
  photo text;
  joined date;
  joining boolean := tg_op = 'INSERT';
  default_designation text := case new.role::text when 'teacher' then 'Teacher' when 'principal' then 'Principal' when 'accountant' then 'Accountant' else 'Admin' end;
begin
  -- Their photo and joining date from their latest request to join
  select r.photo_path, r.joining_date into photo, joined
  from public.access_requests r
  where r.school_id = new.school_id and r.email = new.email and (r.photo_path is not null or r.joining_date is not null)
  order by r.created_at desc
  limit 1;

  select e.id into emp
  from public.employees e
  where e.school_id = new.school_id
    and (lower(e.email) = new.email
      or (length(mobile) = 10 and right(regexp_replace(coalesce(e.phone, ''), '\D', '', 'g'), 10) = mobile))
  order by (lower(e.email) = new.email) desc nulls last
  limit 1;

  if emp is null then
    insert into public.employees (school_id, name, designation, phone, email, joining_date, status, photo_path)
    values (
      new.school_id,
      coalesce(nullif(trim(new.full_name), ''), placeholder),
      coalesce(nullif(trim(new.designation), ''), default_designation),
      nullif(trim(new.phone), ''),
      new.email,
      coalesce(joined, current_date),
      'active',
      photo
    );
  elsif joining then
    update public.employees e set
      email = coalesce(e.email, new.email),
      name = coalesce(nullif(trim(new.full_name), ''), e.name),
      designation = coalesce(nullif(trim(new.designation), ''), e.designation),
      phone = coalesce(nullif(trim(new.phone), ''), e.phone),
      photo_path = coalesce(photo, e.photo_path),
      joining_date = coalesce(joined, e.joining_date),
      status = 'active'
    where e.id = emp;
  else
    update public.employees e set
      email = coalesce(e.email, new.email),
      phone = coalesce(e.phone, nullif(trim(new.phone), '')),
      designation = coalesce(e.designation, nullif(trim(new.designation), '')),
      name = case when e.name = placeholder and nullif(trim(new.full_name), '') is not null then trim(new.full_name) else e.name end,
      photo_path = coalesce(e.photo_path, photo),
      status = case when e.status = 'left' then e.status else 'active' end
    where e.id = emp;
  end if;
  return new;
end
$$;
