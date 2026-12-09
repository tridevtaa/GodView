-- Staff leaving the school. The owner (or anyone with Staff on Edit) sets
-- the last working day and why; the profile keeps a handover checklist.
-- After the last day (straight away if it's today or earlier, otherwise
-- overnight) their app access ends, their classes this session are freed,
-- anyone reporting to them moves up to their manager, and they're marked
-- Left: kept on record as former staff, not deleted.

alter table public.employees
  add column left_on date,
  add column leaving_reason text check (leaving_reason in ('resigned', 'retired', 'contract_ended', 'let_go', 'other')),
  add column leaving_note text check (length(leaving_note) <= 500),
  add column exit_checklist jsonb not null default '{}'::jsonb;

-- What leaving would change, for the confirm screen. Null when not allowed.
create function public.offboard_preview(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  e public.employees;
  mail text;
begin
  select * into e from public.employees where id = p_id;
  if e.id is null or not public.can_wide(e.school_id, 'staff', 2) then
    return null;
  end if;
  mail := lower(e.email);
  return jsonb_build_object(
    'access', (select m.role::text from public.school_members m where m.school_id = e.school_id and m.email = mail),
    'self', mail is not null and mail = public.current_email(),
    'classes', coalesce((
      select jsonb_agg(public.class_text(t.class, t.section) || case when t.is_class_teacher then ' (class teacher)' else '' end order by t.class, t.section)
      from public.teacher_classes t
      where t.school_id = e.school_id and t.email = mail and t.session_id = public.current_session(e.school_id)
    ), '[]'::jsonb),
    'reports', (select count(*) from public.employees r where r.school_id = e.school_id and r.reports_to = e.id and r.status <> 'left'),
    'manager', (select b.name from public.employees b where b.id = e.reports_to)
  );
end
$$;

-- The last day has passed: access, classes and reports go; marked Left.
create function public.finish_leaving(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  e public.employees;
  mail text;
begin
  select * into e from public.employees where id = p_id;
  if e.id is null or e.status = 'left' then
    return;
  end if;
  mail := lower(e.email);
  update public.employees r set reports_to = e.reports_to where r.school_id = e.school_id and r.reports_to = e.id;
  if mail is not null then
    delete from public.teacher_classes t
     where t.school_id = e.school_id and t.email = mail and t.session_id = public.current_session(e.school_id);
    delete from public.school_members m
     where m.school_id = e.school_id and m.email = mail and m.role::text <> 'owner';
  end if;
  update public.employees set status = 'left', left_on = coalesce(left_on, public.ist_today()) where id = e.id;
end
$$;

create function public.offboard_staff(p_id uuid, p_last_day date, p_reason text, p_note text default null) returns text
language plpgsql security definer set search_path = '' as $$
declare
  e public.employees;
  mail text;
begin
  select * into e from public.employees where id = p_id;
  if e.id is null or not public.can_wide(e.school_id, 'staff', 2) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  mail := lower(e.email);
  if mail is not null and mail = public.current_email() then
    raise exception 'is self' using errcode = 'P0001', hint = 'is-self';
  end if;
  if exists (select 1 from public.school_members m where m.school_id = e.school_id and m.email = mail and m.role::text = 'owner') then
    raise exception 'is owner' using errcode = 'P0001', hint = 'is-owner';
  end if;
  if e.status = 'left' then
    raise exception 'already left' using errcode = 'P0001', hint = 'already-left';
  end if;
  update public.employees
     set left_on = coalesce(p_last_day, public.ist_today()), leaving_reason = p_reason, leaving_note = nullif(trim(p_note), '')
   where id = p_id;
  if coalesce(p_last_day, public.ist_today()) <= public.ist_today() then
    perform public.finish_leaving(p_id);
    return 'left';
  end if;
  return 'leaving';
end
$$;

-- Not leaving after all, or back again: active, nothing planned. App
-- access isn't restored by itself; give it again from their profile.
create function public.undo_leaving(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  school uuid;
begin
  select e.school_id into school from public.employees e where e.id = p_id;
  if school is null or not public.can_wide(school, 'staff', 2) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  update public.employees
     set status = 'active', left_on = null, leaving_reason = null, leaving_note = null, exit_checklist = '{}'::jsonb
   where id = p_id;
end
$$;

-- Every night (just after midnight IST): those whose last day was yesterday.
create function public.finish_leavers() returns void
language plpgsql security definer set search_path = '' as $$
declare
  r record;
begin
  for r in select e.id from public.employees e where e.status <> 'left' and e.left_on < public.ist_today() loop
    perform public.finish_leaving(r.id);
  end loop;
end
$$;

revoke execute on function public.offboard_preview(uuid) from public, anon;
revoke execute on function public.offboard_staff(uuid, date, text, text) from public, anon;
revoke execute on function public.undo_leaving(uuid) from public, anon;
revoke execute on function public.finish_leaving(uuid) from public, anon, authenticated;
revoke execute on function public.finish_leavers() from public, anon, authenticated;
grant execute on function public.offboard_preview(uuid) to authenticated;
grant execute on function public.offboard_staff(uuid, date, text, text) to authenticated;
grant execute on function public.undo_leaving(uuid) to authenticated;

select cron.schedule('finish-leavers', '40 18 * * *', $$select public.finish_leavers()$$);

-- Given access again (they rejoined): back to active, nothing planned.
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
      status = 'active',
      left_on = null,
      leaving_reason = null,
      leaving_note = null,
      exit_checklist = '{}'::jsonb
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
