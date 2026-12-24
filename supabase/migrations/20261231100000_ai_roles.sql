-- AI staff: a Transport head and Sales & canvassing join. The Academic
-- coordinator is now the Exam coordinator and has the old one's work too
-- (the role keeps its key, academic). The Parent relations officer goes:
-- birthdays and waiting parents are the Receptionist's.
-- Four new jobs: papers and stops (transport), winback and referrals (sales).

insert into public.ai_roles values
  ('transport', 6, 'Transport head', 2500, 'Dev'),
  ('sales', 7, 'Sales & canvassing', 2000, 'Riya');
update public.ai_roles set title = 'Exam coordinator', name = 'Ira' where role = 'academic';
-- Nobody has hired either; if someone had, this would stop here
delete from public.ai_roles where role in ('exam', 'relations');

-- As in 20261231090000_ai_staff.sql, with the new jobs. families: anyone
-- reached on WhatsApp by hand, the bus drivers too.
create or replace function public.ai_jobs()
returns table (job text, role text, at int, kind text, area text, level int, lead boolean, gap interval)
language sql immutable set search_path = '' as $$
  values
    ('absent', 'receptionist', 1, 'parents', 'attendance', 1, false, interval '20 hours'),
    ('visitors', 'receptionist', 2, 'visitors', 'admissions', 2, false, interval '0'),
    ('replies', 'receptionist', 3, 'staff', 'students', 1, true, interval '20 hours'),
    ('birthdays', 'receptionist', 4, 'parents', 'students', 1, false, interval '20 hours'),
    ('fees', 'accountant', 5, 'parents', 'fees', 1, false, interval '7 days'),
    ('due', 'accountant', 6, 'parents', 'fees', 1, false, interval '14 days'),
    ('checkin', 'hr', 7, 'staff', 'staff', 1, false, interval '20 hours'),
    ('wishes', 'hr', 8, 'staff', 'staff', 1, false, interval '20 hours'),
    ('enquiries', 'admissions', 9, 'families', 'admissions', 1, false, interval '3 days'),
    ('welcome', 'admissions', 10, 'parents', 'admissions', 1, false, interval '60 days'),
    ('exams', 'academic', 11, 'parents', 'results', 1, false, interval '7 days'),
    ('marks', 'academic', 12, 'staff', 'results', 1, true, interval '3 days'),
    ('attendance', 'academic', 13, 'staff', 'attendance', 1, true, interval '2 hours'),
    ('homework', 'academic', 14, 'staff', 'attendance', 1, true, interval '20 hours'),
    ('papers', 'transport', 15, 'families', 'transport', 1, false, interval '7 days'),
    ('stops', 'transport', 16, 'parents', 'transport', 1, false, interval '7 days'),
    ('winback', 'sales', 17, 'families', 'admissions', 1, false, interval '60 days'),
    ('referrals', 'sales', 18, 'parents', 'admissions', 1, false, interval '120 days')
$$;

create or replace function public.ai_found(p_school uuid, p_job text)
returns table (id text, sub text, rupees numeric)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  d date := public.ist_today();
  t time := (now() at time zone 'Asia/Kolkata')::time;
  ses uuid := public.current_session(p_school);
  open_day boolean := public.is_school_day(p_school, public.ist_today());
begin
  case p_job
  when 'absent' then
    return query
    select a.student_id::text, null::text, null::numeric
    from public.attendance a
    where open_day and a.school_id = p_school and a.day = d and a.status = 'absent'
      and not exists (select 1 from public.messages m where m.student_id = a.student_id and m.from_parent and m.created_at > now() - interval '24 hours');
  when 'visitors' then
    return query
    select v.id::text, v.purpose || ', in ' || to_char(v.in_at at time zone 'Asia/Kolkata', 'FMDD Mon, FMHH12:MI am'), null::numeric
    from public.visitors v where v.school_id = p_school and v.out_at is null and v.in_at < now() - interval '4 hours';
  when 'fees', 'due' then
    return query
    select b.student_id::text, null::text, sum(b.balance)
    from public.fee_invoice_balances b
    join public.student_enrolments e on e.student_id = b.student_id and e.session_id = ses and e.status = 'active'
    where b.school_id = p_school and b.balance > 0.009
      and case when p_job = 'fees' then b.due_date < d - 15 else b.due_date between d and d + 5 end
      and not exists (select 1 from public.upi_claims u where u.student_id = b.student_id and u.status = 'pending')
    group by b.student_id;
  when 'checkin' then
    return query
    select m.email, public.role_words(m.role::text), null::numeric
    from public.schools s join public.school_members m on m.school_id = s.id
    where open_day and s.id = p_school and s.checkin_enabled and s.lat is not null and s.lng is not null
      and t between coalesce(s.checkin_late_after, '09:00') and '13:00' and m.role::text <> 'owner'
      and not exists (select 1 from public.staff_checkins k where k.school_id = p_school and k.email = m.email and k.day = d);
  when 'wishes' then
    return query
    select m.email, public.role_words(m.role::text), null::numeric
    from public.school_members m
    where m.school_id = p_school and exists (
      select 1 from public.employees x
      where x.school_id = p_school and lower(x.email) = m.email and x.status = 'active' and to_char(x.dob, 'MMDD') = to_char(d, 'MMDD')
    );
  when 'enquiries' then
    return query
    select a.id::text, a.class_wanted, null::numeric
    from public.admissions a
    where a.school_id = p_school and a.stage in ('enquiry', 'registered') and a.follow_up <= d
      and coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), '')) is not null;
  when 'welcome' then
    return query
    select s.id::text, null::text, null::numeric
    from public.students s join public.student_enrolments e on e.student_id = s.id and e.session_id = ses and e.status = 'active'
    where s.school_id = p_school and s.admission_date between d - 7 and d;
  when 'attendance' then
    return query
    select c.email, string_agg(public.class_text(c.class, c.section), ', ' order by c.class, c.section), null::numeric
    from public.ai_class_teachers(p_school) c
    join public.unmarked_classes(d) u on u.school_id = p_school and u.class = c.class and u.section = c.section
    where open_day and t >= '09:00' group by c.email;
  when 'homework' then
    return query
    select c.email, string_agg(public.class_text(c.class, c.section), ', ' order by c.class, c.section), null::numeric
    from public.ai_class_teachers(p_school) c
    where open_day and t >= '13:00' and not exists (
      select 1 from public.homework h
      where h.school_id = p_school and h.session_id = ses and h.class = c.class and (h.section is null or h.section = c.section)
        and (h.created_at at time zone 'Asia/Kolkata')::date = d
    )
    group by c.email;
  when 'exams' then
    return query
    select e.student_id::text, null::text, null::numeric
    from public.student_enrolments e
    where e.school_id = p_school and e.session_id = ses and e.status = 'active' and exists (
      select 1 from public.datesheets x
      where x.school_id = p_school and x.session_id = ses and x.class = e.class and (x.section is null or x.section = e.section)
        and x.exam_date between d + 1 and d + 3
    );
  when 'marks' then
    return query
    select c.email, string_agg(distinct public.class_text(c.class, c.section) || ' (' || x.exam_name || ')', ', '), null::numeric
    from public.ai_class_teachers(p_school) c
    join (
      select y.class, y.section, y.exam_name, min(y.exam_date) as began
      from public.datesheets y where y.school_id = p_school and y.session_id = ses
      group by y.class, y.section, y.exam_name having max(y.exam_date) between d - 45 and d - 3
    ) x on x.class = c.class and (x.section is null or x.section = c.section)
    where not exists (
      select 1 from public.exam_results r join public.student_enrolments e on e.student_id = r.student_id and e.session_id = ses
      where r.session_id = ses and e.class = c.class and coalesce(e.section, '') = c.section and r.created_at >= x.began
    )
    group by c.email;
  when 'birthdays' then
    return query
    select s.id::text, null::text, null::numeric
    from public.students s join public.student_enrolments e on e.student_id = s.id and e.session_id = ses and e.status = 'active'
    where s.school_id = p_school and to_char(s.dob, 'MMDD') = to_char(d, 'MMDD');
  when 'replies' then
    return query
    select c.email, string_agg(s.name, ', ' order by s.name), null::numeric
    from (
      select distinct on (m.student_id) m.student_id, m.from_parent, m.created_at
      from public.messages m where m.school_id = p_school and m.created_at > now() - interval '14 days'
      order by m.student_id, m.created_at desc
    ) l
    join public.students s on s.id = l.student_id
    join public.student_enrolments e on e.student_id = l.student_id and e.session_id = ses and e.status = 'active'
    join public.ai_class_teachers(p_school) c on c.class = e.class and c.section = coalesce(e.section, '')
    where l.from_parent and l.created_at < now() - interval '24 hours'
    group by c.email;
  when 'papers' then
    return query
    select b.id::text, string_agg(p.paper || case when p.until < d then ' ended ' else ' ends ' end || to_char(p.until, 'FMDD Mon'), ', ' order by p.until), null::numeric
    from public.buses b
    cross join lateral (values
      ('Insurance', b.insurance_until), ('Fitness', b.fitness_until), ('Pollution', b.puc_until), ('Permit', b.permit_until),
      ('Road tax', b.tax_until), ('Fire extinguisher', b.extinguisher_until), ('Licence', b.licence_until)
    ) p (paper, until)
    where b.school_id = p_school and b.status <> 'retired' and p.until <= d + 30
    group by b.id;
  when 'stops' then
    return query
    select e.student_id::text, null::text, null::numeric
    from public.student_enrolments e join public.student_private p on p.student_id = e.student_id
    where e.school_id = p_school and e.session_id = ses and e.status = 'active' and p.uses_bus and p.bus_stop_id is null;
  when 'winback' then -- gone quiet, or lost but not for good: once every two months, for a year
    return query
    select a.id::text, concat_ws(', ', nullif(trim(a.class_wanted), ''), 'asked in ' || to_char(a.created_at at time zone 'Asia/Kolkata', 'FMMonth')), null::numeric
    from public.admissions a
    where a.school_id = p_school and a.created_at > now() - interval '1 year'
      and coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), '')) is not null
      and ((a.stage in ('enquiry', 'registered') and a.follow_up is null and a.created_at < now() - interval '14 days')
        or (a.stage = 'lost' and a.updated_at < now() - interval '30 days'));
  when 'referrals' then -- settled families with nothing overdue
    return query
    select s.id::text, null::text, null::numeric
    from public.students s join public.student_enrolments e on e.student_id = s.id and e.session_id = ses and e.status = 'active'
    where s.school_id = p_school and (s.admission_date is null or s.admission_date < d - 60)
      and not exists (select 1 from public.fee_invoice_balances b where b.student_id = s.id and b.balance > 0.009 and b.due_date < d);
  else
    return;
  end case;
end
$$;

create or replace function public.ai_people(p_school uuid, p_job text)
returns table (id text, name text, sub text, rupees numeric, phone text)
language sql stable security definer set search_path = '' as $$
  select f.id,
    coalesce(st.name, v.name, a.name, 'Bus ' || b.number || coalesce(', ' || nullif(trim(b.driver_name), ''), ''), nullif(trim(m.full_name), ''), split_part(f.id, '@', 1)),
    coalesce(f.sub, public.class_text(e.class, e.section)), round(f.rupees),
    coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), ''), b.driver_phone)
  from public.ai_jobs() j
  cross join lateral public.ai_found(p_school, j.job) f
  left join public.students st on j.kind = 'parents' and st.id::text = f.id and st.school_id = p_school
  left join public.student_enrolments e on j.kind = 'parents' and e.student_id = st.id and e.session_id = public.current_session(p_school)
  left join public.visitors v on j.kind = 'visitors' and v.id::text = f.id
  left join public.admissions a on j.kind = 'families' and a.id::text = f.id
  left join public.buses b on j.job = 'papers' and b.id::text = f.id
  left join public.school_members m on j.kind = 'staff' and m.school_id = p_school and m.email = f.id
  where j.job = p_job and not exists (
    select 1 from public.ai_employee_log l
    where l.school_id = p_school and l.job = p_job and l.created_at > now() - j.gap and f.id = any (l.people)
  )
$$;
