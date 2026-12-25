-- The AI staff do more, and an Admin head joins (paperwork, CBSE).
--   Calls: lists of who to phone, at most 25 a day; a person calls and says how
--     it went (ai_calls, ai_call_done). The AI staff don't phone anyone.
--   Canvassing: a list of names and numbers becomes enquiries from Canvassing.
--   Reports: a few figures for each role, the admissions funnel, positive
--     leads, school papers and CBSE circulars (ai_report).

insert into public.ai_roles values ('office', 8, 'Admin head', 2500, 'Rohan');

-- --------------------------------------------------------------------- calls ---

-- One row for a person, a job and a day; saying it again that day corrects it.
create table public.ai_calls (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  job text not null,
  person text not null, -- an admissions or students id
  day date not null default public.ist_today(),
  result text not null check (result in ('good', 'later', 'missed', 'no')),
  called_by text not null,
  called_name text not null,
  created_at timestamptz not null default now(),
  unique (school_id, person, job, day)
);
create index ai_calls_by_day on public.ai_calls (school_id, job, day);
alter table public.ai_calls enable row level security;
revoke all on public.ai_calls from anon, authenticated;

-- How the last call to someone went (p_job: only that job's calls), and how
-- often in a row nobody answered or it was put off.
create function public.ai_called(p_school uuid, p_person text, p_job text default null)
returns table (last text, day date, missed bigint)
language sql stable security definer set search_path = '' as $$
  with k as (
    select c.result, c.day, c.created_at from public.ai_calls c
    where c.school_id = p_school and c.person = p_person and (p_job is null or c.job = p_job)
  )
  select (select result from k order by created_at desc limit 1), max(k.day),
    count(*) filter (where k.result = 'missed' and k.created_at > coalesce((select max(created_at) from k where result <> 'missed'), '-infinity'))
  from k
$$;

create function public.ai_calls_left(p_school uuid, p_job text) returns bigint
language sql stable security definer set search_path = '' as $$
  select greatest(0, 25 - count(*)) from public.ai_calls c
  where c.school_id = p_school and c.job = p_job and c.day = public.ist_today()
$$;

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
    ('referrals', 'sales', 18, 'parents', 'admissions', 1, false, interval '120 days'),
    -- calls: someone here phones them and says how it went (ai_call_done)
    ('away', 'receptionist', 19, 'calls', 'attendance', 1, false, interval '0'),
    ('owed', 'accountant', 20, 'calls', 'fees', 1, false, interval '0'),
    ('details', 'hr', 21, 'staff', 'staff', 1, false, interval '14 days'),
    ('tests', 'admissions', 22, 'families', 'admissions', 1, false, interval '3 days'),
    ('forms', 'admissions', 23, 'families', 'admissions', 1, false, interval '7 days'),
    ('low', 'academic', 24, 'parents', 'attendance', 1, false, interval '30 days'),
    ('calls', 'sales', 25, 'calls', 'admissions', 2, false, interval '0'),
    ('canvass', 'sales', 26, 'calls', 'admissions', 2, false, interval '0'),
    ('docs', 'office', 27, 'parents', 'students', 1, false, interval '30 days')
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
  when 'low' then -- under 75% over the last 60 days, once enough days are marked
    return query
    select a.student_id::text, public.class_text(e.class, e.section) || ', ' || round(100.0 * count(*) filter (where a.status in ('present', 'late')) / count(*)) || '%', null::numeric
    from public.attendance a join public.student_enrolments e on e.student_id = a.student_id and e.session_id = ses and e.status = 'active'
    where a.school_id = p_school and a.day > d - 60
    group by a.student_id, e.class, e.section
    having count(*) >= 15 and count(*) filter (where a.status in ('present', 'late')) < 0.75 * count(*);
  when 'details' then
    return query
    select m.email, concat_ws(', ', case when nullif(trim(x.phone), '') is null then 'phone number' end, case when x.dob is null then 'date of birth' end,
      case when nullif(trim(x.emergency_phone), '') is null then 'emergency contact' end), null::numeric
    from public.school_members m join public.employees x on x.school_id = m.school_id and lower(x.email) = m.email and x.status = 'active'
    where m.school_id = p_school and m.role::text <> 'owner'
      and (nullif(trim(x.phone), '') is null or x.dob is null or nullif(trim(x.emergency_phone), '') is null);
  when 'docs' then
    return query
    select s.id::text, public.class_text(e.class, e.section) || ': ' || concat_ws(', ', case when s.birth_cert_path is null then 'birth certificate' end, case when s.aadhaar_doc_path is null then 'Aadhaar' end), null::numeric
    from public.students s join public.student_enrolments e on e.student_id = s.id and e.session_id = ses and e.status = 'active'
    where s.school_id = p_school and (s.birth_cert_path is null or s.aadhaar_doc_path is null);
  when 'forms' then
    return query
    select a.id::text, concat_ws(', ', case when a.birth_cert_path is null then 'birth certificate' end, case when a.aadhaar_doc_path is null then 'Aadhaar' end), null::numeric
    from public.admissions a
    where a.school_id = p_school and a.stage = 'registered' and (a.birth_cert_path is null or a.aadhaar_doc_path is null)
      and coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), '')) is not null;
  when 'tests' then
    return query
    select a.id::text, concat_ws(', ', nullif(trim(a.class_wanted), ''), to_char(a.test_on, 'FMDD Mon')), null::numeric
    from public.admissions a
    where a.school_id = p_school and a.stage in ('enquiry', 'registered') and a.test_on between d and d + 2 and a.test_result is null
      and coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), '')) is not null;
  -- Calls: at most 25 a day for each job, a person not reached again next day,
  -- three times at most
  when 'calls', 'canvass' then
    return query
    select a.id::text, concat_ws(', ', nullif(trim(a.class_wanted), ''), case when p_job = 'calls' then 'asked ' || to_char(a.created_at at time zone 'Asia/Kolkata', 'FMDD Mon') end, case c.last when 'later' then 'asked for a call later' when 'missed' then 'no answer last time' end), null::numeric
    from public.admissions a
    cross join lateral public.ai_called(p_school, a.id::text) c
    where a.school_id = p_school and a.stage = 'enquiry'
      and coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), '')) is not null
      and case when p_job = 'canvass' then a.source = 'Canvassing' else a.source is distinct from 'Canvassing' and a.created_at > now() - interval '30 days' end
      and (c.last is null or (c.last in ('later', 'missed') and c.day < d and c.missed < 3))
    order by c.last = 'later' desc nulls last, a.created_at desc, a.id
    limit public.ai_calls_left(p_school, p_job);
  when 'owed' then
    return query
    select b.student_id::text, null::text, sum(b.balance)
    from public.fee_invoice_balances b
    join public.student_enrolments e on e.student_id = b.student_id and e.session_id = ses and e.status = 'active'
    cross join lateral public.ai_called(p_school, b.student_id::text, p_job) c
    where b.school_id = p_school and b.balance > 0.009 and b.due_date < d - 60
      and not exists (select 1 from public.upi_claims u where u.student_id = b.student_id and u.status = 'pending')
      and (c.last is null or c.day < d - 14 or (c.last in ('later', 'missed') and c.day < d and c.missed < 3))
    group by b.student_id order by sum(b.balance) desc, b.student_id
    limit public.ai_calls_left(p_school, p_job);
  when 'away' then -- the last three marked days, all absent, and no word from home
    return query
    select x.student_id::text, null::text, null::numeric
    from (
      select a.student_id, a.status, a.day, row_number() over (partition by a.student_id order by a.day desc) as nth
      from public.attendance a where a.school_id = p_school and a.day > d - 10
    ) x
    join public.student_enrolments e on e.student_id = x.student_id and e.session_id = ses and e.status = 'active'
    cross join lateral public.ai_called(p_school, x.student_id::text, p_job) c
    where x.nth <= 3
      and not exists (select 1 from public.messages m where m.student_id = x.student_id and m.from_parent and m.created_at > now() - interval '3 days')
      and (c.last is null or c.day < d - 7 or (c.last in ('later', 'missed') and c.day < d and c.missed < 3))
    group by x.student_id having count(*) = 3 and bool_and(x.status = 'absent') and max(x.day) >= d - 3
    order by x.student_id limit public.ai_calls_left(p_school, p_job);
  when 'winback' then -- gone quiet, or lost but not for good: once every two months, for a year
    return query
    select a.id::text, concat_ws(', ', nullif(trim(a.class_wanted), ''), 'asked in ' || to_char(a.created_at at time zone 'Asia/Kolkata', 'FMMonth')), null::numeric
    from public.admissions a
    where a.school_id = p_school and a.created_at > now() - interval '1 year'
      and coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), '')) is not null
      and ((a.stage in ('enquiry', 'registered') and a.follow_up is null and a.created_at < now() - interval '14 days')
        or (a.stage = 'lost' and a.updated_at < now() - interval '30 days'))
      -- Not those who said no on the phone, nor a list nobody has called yet
      and case (select c.last from public.ai_called(p_school, a.id::text) c) when 'no' then false else true end
      and (a.source is distinct from 'Canvassing' or exists (select 1 from public.ai_calls k where k.school_id = p_school and k.person = a.id::text));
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
    coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), ''), b.driver_phone,
      nullif(trim(sp.parent_phone), ''), nullif(trim(sp.father_phone), ''), nullif(trim(sp.mother_phone), ''))
  from public.ai_jobs() j
  cross join lateral public.ai_found(p_school, j.job) f
  left join public.students st on (j.kind = 'parents' or j.job in ('owed', 'away')) and st.id::text = f.id and st.school_id = p_school
  left join public.student_enrolments e on e.student_id = st.id and e.session_id = public.current_session(p_school)
  left join public.visitors v on j.kind = 'visitors' and v.id::text = f.id
  left join public.admissions a on (j.kind = 'families' or j.job in ('calls', 'canvass')) and a.id::text = f.id and a.school_id = p_school
  -- A child's numbers only for those who may see student details
  left join public.student_private sp on j.job in ('owed', 'away') and sp.student_id = st.id and public.can_wide(p_school, 'students', 1)
  left join public.buses b on j.job = 'papers' and b.id::text = f.id
  left join public.school_members m on j.kind = 'staff' and m.school_id = p_school and m.email = f.id
  where j.job = p_job and not exists (
    select 1 from public.ai_employee_log l
    where l.school_id = p_school and l.job = p_job and l.created_at > now() - j.gap and f.id = any (l.people)
  )
$$;

-- How a call went. Interested: they are to be followed up in two days. Not
-- interested: the enquiry is closed. Corrected the same day, both are undone.
create function public.ai_call_done(p_school uuid, p_job text, p_person text, p_result text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  who text := public.current_email();
  nm text;
  before text;
  d date := public.ist_today();
begin
  if not public.runs_school(p_school) or not public.ai_may(p_school, p_job) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.schools s join public.ai_staff x on x.school_id = s.id and x.status = 'working'
    join public.ai_jobs() j on j.role = x.role
    where s.id = p_school and s.plan = 'premium' and j.job = p_job and j.kind = 'calls'
  ) then
    raise exception 'not hired';
  end if;
  perform pg_advisory_xact_lock(hashtext('ai_employee:' || p_school || p_job));
  select c.result into before from public.ai_calls c where c.school_id = p_school and c.job = p_job and c.person = p_person and c.day = d;
  if before is null and not exists (select 1 from public.ai_people(p_school, p_job) y where y.id = p_person) then
    raise exception 'done already';
  end if;
  select coalesce(nullif(trim(m.full_name), ''), split_part(m.email, '@', 1)) into nm
  from public.school_members m where m.school_id = p_school and m.email = who;
  insert into public.ai_calls (school_id, job, person, day, result, called_by, called_name) values (p_school, p_job, p_person, d, p_result, who, nm)
  on conflict (school_id, person, job, day) do update set result = excluded.result, called_by = excluded.called_by, called_name = excluded.called_name, created_at = now();

  if p_job in ('calls', 'canvass') then
    if before = 'no' and p_result <> 'no' then
      update public.admissions a set stage = coalesce(a.lost_from, 'enquiry'), lost_from = null, lost_reason = null
      where a.school_id = p_school and a.id::text = p_person and a.stage = 'lost' and a.lost_reason = 'Not interested';
    elsif before = 'good' and p_result <> 'good' then
      update public.admissions a set follow_up = null where a.school_id = p_school and a.id::text = p_person and a.follow_up = d + 2;
    end if;
    if p_result = 'good' then
      update public.admissions a set follow_up = d + 2
      where a.school_id = p_school and a.id::text = p_person and a.stage = 'enquiry' and (a.follow_up is null or a.follow_up <= d);
    elsif p_result = 'no' then
      update public.admissions a set stage = 'lost', lost_from = a.stage, lost_reason = 'Not interested', follow_up = null
      where a.school_id = p_school and a.id::text = p_person and a.stage = 'enquiry';
    end if;
  end if;
end
$$;

-- p_rows: [{ name, phone, class }]. Numbers already in Admissions, or of a
-- child who studies here, are left out.
create function public.add_canvass_list(p_school uuid, p_rows jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  n int;
begin
  if not public.is_school_admin(p_school) or not public.can_wide(p_school, 'admissions', 2) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) not between 1 and 2000 then
    raise exception 'bad list';
  end if;
  perform pg_advisory_xact_lock(hashtext('canvass:' || p_school));
  with rows as (
    select distinct on (tel) tel, nm, cls from (
      select right(regexp_replace(coalesce(r ->> 'phone', ''), '\D', '', 'g'), 10) as tel,
        left(coalesce(nullif(trim(r ->> 'name'), ''), 'Family'), 80) as nm, left(nullif(trim(r ->> 'class'), ''), 40) as cls
      from jsonb_array_elements(p_rows) r
    ) x where tel ~ '^[6-9][0-9]{9}$' order by tel, nm
  ), known as (
    select right(regexp_replace(t, '\D', '', 'g'), 10) as tel
    from public.admissions a cross join lateral unnest(array[a.parent_phone, a.mother_phone]) t where a.school_id = p_school
    union
    select right(regexp_replace(t, '\D', '', 'g'), 10)
    from public.student_private p join public.student_enrolments e on e.student_id = p.student_id and e.session_id = public.current_session(p_school) and e.status = 'active'
    cross join lateral unnest(array[p.parent_phone, p.father_phone, p.mother_phone]) t where p.school_id = p_school
  )
  insert into public.admissions (school_id, stage, name, class_wanted, parent_phone, source, created_by)
  select p_school, 'enquiry', r.nm, r.cls, r.tel, 'Canvassing', public.current_email()
  from rows r where not exists (select 1 from known k where k.tel = r.tel);
  get diagnostics n = row_count;
  return jsonb_build_object('added', n, 'skipped', jsonb_array_length(p_rows) - n);
end
$$;

-- ------------------------------------------------------------- school papers ---

-- What the school itself must keep valid: affiliation, fire safety, and so on.
create table public.school_papers (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 60),
  until date not null,
  created_by text not null default public.current_email(),
  created_at timestamptz not null default now()
);
create index school_papers_until on public.school_papers (school_id, until);
alter table public.school_papers enable row level security;
revoke all on public.school_papers from anon, authenticated;
grant select, insert, update (name, until), delete on public.school_papers to authenticated;
create policy "who runs the school reads its papers" on public.school_papers for select to authenticated using (public.runs_school(school_id));
create policy "admins add school papers" on public.school_papers for insert to authenticated with check (public.is_school_admin(school_id) and created_by = public.current_email());
create policy "admins change school papers" on public.school_papers for update to authenticated using (public.is_school_admin(school_id)) with check (public.is_school_admin(school_id));
create policy "admins remove school papers" on public.school_papers for delete to authenticated using (public.is_school_admin(school_id));

-- ----------------------------------------------------------- CBSE circulars ---

-- The newest from CBSE's own pages, read twice a day: cbse_ask sends for the
-- pages, cbse_read keeps what came back. Titles and links only.
create table public.cbse_circulars (
  url text primary key,
  title text not null,
  issued_on date, -- null: already there the first time we looked
  found_at timestamptz not null default now()
);
create table public.cbse_asked (request bigint primary key, page text not null, at timestamptz not null default now());
alter table public.cbse_circulars enable row level security;
alter table public.cbse_asked enable row level security;
revoke all on public.cbse_circulars, public.cbse_asked from anon, authenticated;

create function public.cbse_ask() returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.cbse_asked where at < now() - interval '1 day';
  insert into public.cbse_asked (request, page)
  select net.http_get(url := p, timeout_milliseconds := 30000), p
  from unnest(array['https://www.cbse.gov.in/cbsenew/cbse.html', 'https://cbseacademic.nic.in/circulars.html']) p;
end
$$;

create function public.cbse_keep(p_page text, p_html text) returns int
language plpgsql security definer set search_path = '' as $$
declare
  academic boolean := p_page like '%cbseacademic%';
  first_time boolean := not exists (select 1 from public.cbse_circulars c where (c.url like '%cbseacademic%') = (p_page like '%cbseacademic%'));
  d date := public.ist_today();
  n int;
begin
  insert into public.cbse_circulars (url, title, issued_on)
  select distinct on (y.url) y.url, y.title, case when academic then case when not first_time then d end else y.day end
  from (
    select regexp_replace(p_page, '[^/]+$', '') || replace(x.href, ' ', '%20') as url, x.nth,
      left(trim(regexp_replace(regexp_replace(replace(replace(regexp_replace(x.words, '<[^>]+>', ' ', 'g'), '&amp;', '&'), '&nbsp;', ' '),
        '\s*\([0-9.]+ *[KM]B *\).*$', ''), '\s+', ' ', 'g')), 300) as title,
      -- Their file names end in the day: ..._24122026.pdf
      case when x.stamp is not null then make_date(right(x.stamp, 4)::int, substr(x.stamp, 3, 2)::int, left(x.stamp, 2)::int) end as day
    from (
      select nth, substring(part from 'href="([^"]+)"') as href, substring(split_part(part, '</a>', 1) from '>(.*)$') as words,
        substring(substring(part from 'href="([^"]+)"') from '_((?:0[1-9]|[12][0-9])(?:0[1-9]|1[0-2])20[0-9][0-9])\.pdf$') as stamp
      from regexp_split_to_table(p_html, '<a ') with ordinality t (part, nth)
    ) x
    where x.href ~ case when academic then '^web_material/Circulars/[0-9]{4}/[^<>]+\.pdf$' else '^documents/[^<>]+\.pdf$' end
    order by x.nth limit case when academic then 10 else 60 end
  ) y
  where length(y.title) > 12 and y.title !~* '^(press|message)|ctet'
    and (academic or y.day between d - 90 and d + 1)
  order by y.url, y.nth
  on conflict (url) do nothing;
  get diagnostics n = row_count;
  return n;
end
$$;

create function public.cbse_read() returns void
language plpgsql security definer set search_path = '' as $$
declare
  r record;
begin
  for r in
    select a.request, a.page, h.content from public.cbse_asked a join net._http_response h on h.id = a.request
    where h.status_code = 200 and h.content is not null
  loop
    begin
      perform public.cbse_keep(r.page, r.content);
    exception when others then
      raise warning 'cbse: %', sqlerrm; -- their page changed; what we have stays
    end;
    delete from public.cbse_asked where request = r.request;
  end loop;
end
$$;

-- 7 am and 3 pm in India
select cron.schedule('cbse-ask', '30 1,9 * * *', 'select public.cbse_ask()');
select cron.schedule('cbse-read', '35 1,9 * * *', 'select public.cbse_read()');

-- ------------------------------------------------------------------- reports ---

-- figures: [{ k, n, of }], the words are the app's. Only for someone at work,
-- and only what this person may see.
create function public.ai_report(p_school uuid, p_role text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  d date := public.ist_today();
  m0 date := date_trunc('month', public.ist_today())::date;
  ses uuid := public.current_session(p_school);
  f jsonb := '[]';
  extra jsonb := '{}';
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.ai_staff x join public.schools s on s.id = x.school_id
    where x.school_id = p_school and x.role = p_role and x.status = 'working' and s.plan = 'premium'
  ) or not public.can_wide(p_school, case p_role when 'accountant' then 'fees' when 'hr' then 'staff' when 'admissions' then 'admissions' when 'sales' then 'admissions'
      when 'academic' then 'attendance' when 'transport' then 'transport' else 'students' end, 1) then
    return jsonb_build_object('figures', f);
  end if;
  case p_role
  when 'receptionist' then
    select jsonb_build_array(
      jsonb_build_object('k', 'answered', 'n', count(*) filter (where x.answered), 'of', count(*)),
      jsonb_build_object('k', 'visitors', 'n', case when public.can_wide(p_school, 'admissions', 1) then (select count(*) from public.visitors v where v.school_id = p_school and v.in_at >= m0::timestamp at time zone 'Asia/Kolkata') end))
    into f
    from (
      select exists (select 1 from public.messages r where r.student_id = m.student_id and not r.from_parent and r.created_at between m.created_at and m.created_at + interval '1 day') as answered, m.created_at
      from public.messages m where m.school_id = p_school and m.from_parent and m.created_at > now() - interval '30 days'
    ) x where x.answered or x.created_at < now() - interval '1 day';
  when 'accountant' then
    select jsonb_build_array(
      jsonb_build_object('k', 'collected', 'n', (select coalesce(round(sum(p.amount)), 0) from public.fee_payments p where p.school_id = p_school and p.status = 'success' and p.paid_on between m0 and d)),
      jsonb_build_object('k', 'overdue', 'n', coalesce(round(sum(o.owed)), 0)),
      jsonb_build_object('k', 'clear', 'n', count(*) filter (where o.owed is null), 'of', count(*)))
    into f
    from public.student_enrolments e
    left join (
      select b.student_id, sum(b.balance) as owed from public.fee_invoice_balances b
      where b.school_id = p_school and b.balance > 0.009 and b.due_date < d group by b.student_id
    ) o on o.student_id = e.student_id
    where e.school_id = p_school and e.session_id = ses and e.status = 'active';
  when 'hr' then
    select jsonb_build_array(
      (select jsonb_build_object('k', 'ontime', 'n', count(*) filter (where (k.in_at at time zone 'Asia/Kolkata')::time <= coalesce(s.checkin_late_after, '09:00')), 'of', count(*))
       from public.schools s join public.staff_checkins k on k.school_id = s.id where s.id = p_school and s.checkin_enabled and k.day >= m0),
      jsonb_build_object('k', 'records', 'n', count(*) filter (where nullif(trim(x.phone), '') is not null and x.dob is not null and nullif(trim(x.emergency_phone), '') is not null), 'of', count(*)))
    into f from public.employees x where x.school_id = p_school and x.status = 'active';
  when 'admissions' then
    select jsonb_build_array(
      jsonb_build_object('k', 'asked', 'n', count(*) filter (where (a.created_at at time zone 'Asia/Kolkata')::date >= m0 and a.source is distinct from 'Canvassing')),
      jsonb_build_object('k', 'joined', 'n', count(*) filter (where a.stage = 'admitted' and a.admitted_on >= m0)),
      (select jsonb_build_object('k', 'seats', 'n', coalesce(sum(least(t.n, g.seats)), 0), 'of', coalesce(sum(g.seats), 0))
       from public.school_grades g cross join lateral (
         select count(*) as n from public.student_enrolments e where e.school_id = p_school and e.session_id = ses and e.status = 'active' and e.class = g.code
       ) t where g.school_id = p_school and g.seats > 0))
    into f from public.admissions a where a.school_id = p_school;
  when 'academic' then
    select jsonb_build_array(
      (select jsonb_build_object('k', 'present', 'n', count(*) filter (where a.status in ('present', 'late')), 'of', count(*)) from public.attendance a where a.school_id = p_school and a.day between m0 and d),
      jsonb_build_object('k', 'homework', 'n', count(*) filter (where exists (
        select 1 from public.homework h where h.school_id = p_school and h.session_id = ses and h.class = c.class and (h.section is null or h.section = c.section) and h.created_at > now() - interval '7 days'
      )), 'of', count(*)))
    into f from (select distinct e.class, coalesce(e.section, '') as section from public.student_enrolments e where e.school_id = p_school and e.session_id = ses and e.status = 'active') c;
  when 'transport' then
    select jsonb_build_array(
      jsonb_build_object('k', 'riders', 'n', count(*), 'of', (select coalesce(sum(b.seats), 0) from public.buses b where b.school_id = p_school and b.status <> 'retired')),
      jsonb_build_object('k', 'stops', 'n', count(p.bus_stop_id), 'of', count(*)),
      (select jsonb_build_object('k', 'buses', 'n', count(*) filter (where least(b.insurance_until, b.fitness_until, b.puc_until, b.permit_until, b.tax_until, b.extinguisher_until, b.licence_until) >= d), 'of', count(*))
       from public.buses b where b.school_id = p_school and b.status <> 'retired'))
    into f
    from public.student_enrolments e join public.student_private p on p.student_id = e.student_id
    where e.school_id = p_school and e.session_id = ses and e.status = 'active' and p.uses_bus;
  when 'sales' then
    -- A year of families, each step part of the one before
    select jsonb_build_array(
      jsonb_build_object('k', 'families', 'n', count(*), 'of', count(*)),
      jsonb_build_object('k', 'keen', 'n', count(*) filter (where x.keen or x.registered), 'of', count(*)),
      jsonb_build_object('k', 'registered', 'n', count(*) filter (where x.registered), 'of', count(*)),
      jsonb_build_object('k', 'admitted', 'n', count(*) filter (where x.stage = 'admitted'), 'of', count(*)))
    into f
    from (
      select a.stage, a.registered_on is not null or a.stage in ('registered', 'admitted') as registered, c.last is not distinct from 'good' as keen
      from public.admissions a cross join lateral public.ai_called(p_school, a.id::text) c
      where a.school_id = p_school and a.created_at > now() - interval '1 year'
    ) x;
    extra := jsonb_build_object('leads', (
      select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', y.id, 'name', y.name, 'sub', y.class_wanted, 'phone', y.phone, 'on', y.day)) order by y.day desc, y.name), '[]')
      from (
        select a.id, a.name, nullif(trim(a.class_wanted), '') as class_wanted, coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), '')) as phone, c.day
        from public.admissions a cross join lateral public.ai_called(p_school, a.id::text) c
        where a.school_id = p_school and a.stage = 'enquiry' and c.last = 'good' and c.day > d - 14
        order by c.day desc, a.name limit 20
      ) y
    ));
  when 'office' then
    select jsonb_build_array(
      jsonb_build_object('k', 'documents', 'n', count(*) filter (where s.birth_cert_path is not null and s.aadhaar_doc_path is not null), 'of', count(*)),
      (select jsonb_build_object('k', 'papers', 'n', count(*) filter (where p.until >= d), 'of', count(*)) from public.school_papers p where p.school_id = p_school))
    into f
    from public.student_enrolments e join public.students s on s.id = e.student_id
    where e.school_id = p_school and e.session_id = ses and e.status = 'active';
    extra := jsonb_build_object(
      'papers', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'until', p.until) order by p.until, p.name), '[]') from public.school_papers p where p.school_id = p_school),
      'circulars', (
        select coalesce(jsonb_agg(jsonb_build_object('title', c.title, 'url', c.url, 'on', c.issued_on) order by c.issued_on desc, c.title), '[]')
        from (select * from public.cbse_circulars x where x.issued_on > d - 60 order by x.issued_on desc, x.title limit 12) c
      ));
  else
    null;
  end case;
  return jsonb_build_object('figures', f) || extra;
end
$$;

create or replace function public.ai_history(p_school uuid, p_role text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  month_start timestamptz := date_trunc('month', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata';
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return (
    with logs as materialized (
      select l.id, l.job, l.people, l.students, l.recipients, l.approved_name, l.created_at as at, j.kind
      from public.ai_employee_log l
      join public.ai_jobs() j on j.job = l.job
      where l.school_id = p_school and j.role = p_role and public.ai_may(p_school, l.job)
        and l.created_at > least(month_start, now() - interval '60 days')
    ),
    -- Calls people made from the lists, a row for each day
    calls as materialized (
      select md5(k.job || k.day)::uuid as id, k.job, max(k.created_at) as at, count(*) as n, count(*) filter (where k.result = 'good') as good,
        string_agg(distinct k.called_name, ', ') as by, (array_agg(k.person order by k.result = 'good' desc, k.created_at))[1:3] as people
      from public.ai_calls k join public.ai_jobs() j on j.job = k.job
      where k.school_id = p_school and j.role = p_role and public.ai_may(p_school, k.job)
        and k.created_at > least(month_start, now() - interval '60 days')
      group by k.job, k.day
    ),
    -- What came of it, one row per person it worked for
    results as materialized (
      select distinct l.id, l.at, 'replied' as what, m.student_id::text as who, null::uuid as payment, null::numeric as amount
      from logs l join public.messages m on m.school_id = p_school and m.student_id = any (l.students)
      where l.job in ('absent', 'stops', 'docs', 'low') and m.from_parent and m.created_at between l.at and l.at + interval '7 days'
      union all
      select l.id, l.at, 'paid', p.student_id::text, p.id, p.amount
      from logs l join public.fee_payments p on p.school_id = p_school and p.student_id = any (l.students)
      where l.job in ('fees', 'due') and p.status = 'success' and p.created_at between l.at and l.at + interval '30 days'
        and p.paid_on >= (l.at at time zone 'Asia/Kolkata')::date
      union all
      select l.id, l.at, 'registered', a.id::text, null, null
      from logs l join public.admissions a on a.school_id = p_school and a.id::text = any (l.people)
      where l.job in ('enquiries', 'winback', 'forms', 'tests') and a.stage in ('registered', 'admitted')
        and greatest(a.registered_on, a.admitted_on) >= (l.at at time zone 'Asia/Kolkata')::date
      union all
      select l.id, l.at, 'arrived', k.email, null, null
      from logs l join public.staff_checkins k on k.school_id = p_school and k.email = any (l.people)
      where l.job = 'checkin' and k.day = (l.at at time zone 'Asia/Kolkata')::date and k.in_at > l.at
    )
    select jsonb_build_object(
      'since', (select x.started_at from public.ai_staff x where x.school_id = p_school and x.role = p_role and x.status = 'working'),
      'month', jsonb_build_object(
        'done', (select count(*) from logs where at >= month_start),
        'called', (select coalesce(sum(n), 0) from calls where at >= month_start),
        'keen', (select coalesce(sum(good), 0) from calls where at >= month_start and job in ('calls', 'canvass')),
        'people', (select count(distinct w) from logs, unnest(people) w where at >= month_start),
        'replied', (select count(distinct who) from results where what = 'replied' and at >= month_start),
        'registered', (select count(distinct who) from results where what = 'registered' and at >= month_start),
        'arrived', (select count(distinct (id, who)) from results where what = 'arrived' and at >= month_start),
        'paid', (select coalesce(round(sum(amount)), 0) from (select distinct payment, amount from results where what = 'paid' and at >= month_start) y)
      ),
      'done', (
        select coalesce(jsonb_agg(z.line order by z.at desc), '[]') from (
        select l.at, (jsonb_build_object('id', l.id, 'job', l.job, 'count', l.recipients, 'by', l.approved_name, 'at', l.at,
          'names', n.names, 'good', r.good, 'rupees', r.rupees)) as line
        from (select * from logs order by at desc limit 50) l
        cross join lateral (
          select count(distinct x.who) as good, round(sum(x.amount)) as rupees from results x where x.id = l.id
        ) r
        cross join lateral (
          select coalesce(jsonb_agg(z.name order by z.ord), '[]') as names
          from (
            select w.ord, coalesce(st.name, v.name, a.name, 'Bus ' || b.number, nullif(trim(m.full_name), '')) as name
            from unnest(l.people) with ordinality w (id, ord)
            left join public.students st on l.kind = 'parents' and st.id::text = w.id and st.school_id = p_school
            left join public.visitors v on l.kind = 'visitors' and v.id::text = w.id and v.school_id = p_school
            left join public.admissions a on l.kind = 'families' and a.id::text = w.id and a.school_id = p_school
            left join public.buses b on l.job = 'papers' and b.id::text = w.id and b.school_id = p_school
            left join public.school_members m on l.kind = 'staff' and m.school_id = p_school and m.email = w.id
            where w.ord <= 3
          ) z where z.name is not null
        ) n
        union all
        select k.at, jsonb_build_object('id', k.id, 'job', k.job, 'count', k.n, 'by', k.by, 'at', k.at, 'good', k.good, 'names', (
          select coalesce(jsonb_agg(coalesce(st.name, a.name) order by w.ord), '[]')
          from unnest(k.people) with ordinality w (id, ord)
          left join public.students st on k.job in ('owed', 'away') and st.id::text = w.id and st.school_id = p_school
          left join public.admissions a on k.job in ('calls', 'canvass') and a.id::text = w.id and a.school_id = p_school
          where coalesce(st.name, a.name) is not null
        )) from calls k
        ) z
      )
    )
  );
end
$$;

create or replace function public.nudge_push(p_log uuid)
returns table (sub_endpoint text, sub_p256dh text, sub_auth text, title text, body text, url text, platform text)
language plpgsql security definer set search_path = '' as $$
declare
  l public.ai_employee_log;
  school text;
begin
  update public.ai_employee_log x set pushed_at = now()
  where x.id = p_log and jsonb_array_length(x.classes) > 0 and x.pushed_at is null and x.created_at > now() - interval '10 minutes'
  returning * into l;
  if l.id is null then
    return;
  end if;
  select s.name into school from public.schools s where s.id = l.school_id;
  return query
  select d.endpoint, d.p256dh, d.auth, w.title, left(w.words || case when w.names then c ->> 'what' else '' end, 180), w.go, d.platform
  from jsonb_array_elements(l.classes) c
  join public.staff_devices() d on d.email = lower(c ->> 'email')
  join (values
    ('attendance', 'Attendance', 'Please mark attendance for ', true, '/?go=attendance'),
    ('homework', 'Homework', 'No homework yet today for ', true, '/?go=homework'),
    ('marks', 'Results', 'Please enter the marks for ', true, '/?go=results'),
    ('replies', 'Messages', 'Parents are waiting for a reply: ', true, '/?go=requests'),
    ('checkin', 'Check-in', 'You haven’t checked in yet today', false, '/'),
    ('details', 'Your details', 'Please give the office your ', true, '/'),
    ('wishes', 'Happy birthday!', 'Best wishes from everyone at ' || school, false, '/')
  ) w (job, title, words, names, go) on w.job = l.job;
end
$$;

revoke all on function public.ai_called(uuid, text, text), public.ai_calls_left(uuid, text), public.cbse_ask(), public.cbse_keep(text, text), public.cbse_read() from public, anon, authenticated;
revoke all on function public.ai_call_done(uuid, text, text, text), public.add_canvass_list(uuid, jsonb), public.ai_report(uuid, text) from public, anon;
grant execute on function public.ai_call_done(uuid, text, text, text), public.add_canvass_list(uuid, jsonb), public.ai_report(uuid, text) to authenticated;
