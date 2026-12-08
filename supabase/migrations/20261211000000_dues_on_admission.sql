-- New admissions get their dues straight away. Before, dues only came when
-- someone pressed "Create dues" in Fee structure, so a student admitted
-- after that had none (and their bus stop's dues were missed too: the app
-- saves the stop before the class, so create_transport_dues found no
-- enrolment yet).
--
-- create_student_dues(student, session): the student's class fees (the
-- fee structure lines for their class and stream, as generate_invoices picks
-- them) and their bus stop's fees, from this month on. Months before they
-- joined aren't charged. Dues already there are kept (no duplicates).
-- Runs when a student is enrolled active in the current session, or made
-- active again; fee editors can also run it from the student's Fees tab
-- (students admitted before this).

create function public.create_student_dues(p_student uuid, p_session uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare
  ses public.academic_sessions;
  enr public.student_enrolments;
  start_year int;
  line public.fee_schedule;
  this_month date := date_trunc('month', current_date)::date;
  inserted int := 0;
  n int;
begin
  select * into enr from public.student_enrolments e where e.student_id = p_student and e.session_id = p_session and e.status = 'active';
  select * into ses from public.academic_sessions where id = p_session;
  if enr.student_id is null or ses.id is null then
    return 0;
  end if;
  start_year := coalesce(extract(year from ses.starts_on)::int, split_part(ses.name, '-', 1)::int);

  -- Class fees: the most specific line of each fee that fits the class
  for line in
    select f.* from public.fee_schedule f
    where f.session_id = p_session and f.stop_id is null
      and public.fee_line_matches(f.class, f.streams, enr.class, enr.stream)
      and not exists (
        select 1 from public.fee_schedule o
        where o.session_id = p_session and o.head_id = f.head_id and o.id <> f.id and o.stop_id is null
          and public.fee_line_rank(o.class, o.streams) > public.fee_line_rank(f.class, f.streams)
          and public.fee_line_matches(o.class, o.streams, enr.class, enr.stream)
      )
  loop
    -- Has dues for this fee already (imported, or made by hand): leave it
    continue when exists (
      select 1 from public.fee_invoices x
      where x.student_id = p_student and x.session_id = p_session and x.head_id = line.head_id and x.period <> 'opening'
    );
    insert into public.fee_invoices (school_id, session_id, student_id, head_id, period, label, amount, due_date)
    select ses.school_id, p_session, p_student, line.head_id, i.inst_period, i.inst_label, i.inst_amount, i.inst_due
    from public.fee_instalments(line, enr.fee_plan_id, start_year) i
    where i.inst_month >= this_month -- before they joined
       -- a one-time fee (admission, annual) is charged even mid-year
       or (select count(*) from public.fee_instalments(line, null, start_year)) = 1
    on conflict (student_id, session_id, head_id, period) do nothing;
    get diagnostics n = row_count;
    inserted := inserted + n;
  end loop;

  -- Bus stop fees (current session only, as create_transport_dues works)
  if p_session = public.current_session(ses.school_id) then
    inserted := inserted + public.create_transport_dues(p_student);
  end if;
  return inserted;
end
$$;
revoke execute on function public.create_student_dues(uuid, uuid) from public, anon, authenticated;

-- The Fees tab's button: fee editors only
create function public.make_student_dues(p_student uuid, p_session uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare
  sch uuid;
begin
  select school_id into sch from public.student_enrolments where student_id = p_student and session_id = p_session;
  if sch is null or not public.can_wide(sch, 'fees', 2) then
    raise exception 'not allowed';
  end if;
  return public.create_student_dues(p_student, p_session);
end
$$;
revoke execute on function public.make_student_dues(uuid, uuid) from public, anon;
grant execute on function public.make_student_dues(uuid, uuid) to authenticated;

create function public.student_enrolments_dues() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status <> 'active' or (tg_op = 'UPDATE' and old.status = 'active') then
    return null;
  end if;
  if new.session_id is distinct from public.current_session(new.school_id) then
    return null;
  end if;
  perform public.create_student_dues(new.student_id, new.session_id);
  return null;
end
$$;
revoke execute on function public.student_enrolments_dues() from public, anon, authenticated;

create trigger student_enrolments_dues after insert or update of status on public.student_enrolments
  for each row execute function public.student_enrolments_dues();
