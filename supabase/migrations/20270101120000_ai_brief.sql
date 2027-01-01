-- The AI staff get three new skills, and a morning brief.
--   upi: lines up the UPI payments parents say they made and flags the odd ones
--     (ai_upi). A person looks in the bank and confirms each, as before.
--   cover: lessons without a teacher today, and who is free for each (ai_cover).
--     A person decides; the teacher gets a notification (ai_cover_set).
--   fell: children whose marks fell 10 points or more since the exam before.
--   ai_brief: what each of them has to tell, for the stories in the app. The
--     owner's 8 am notification opens with it (daily_push).

-- -------------------------------------------------------------- substitutes ---

-- Said by hand: this teacher is away today (or is here after all, whatever the
-- check-ins say).
create table public.staff_away (
  school_id uuid not null references public.schools (id) on delete cascade,
  email text not null check (email = lower(email)),
  day date not null default public.ist_today(),
  away boolean not null,
  said_by text not null,
  primary key (school_id, email, day)
);
-- Who takes a lesson instead, for one day
create table public.class_covers (
  school_id uuid not null references public.schools (id) on delete cascade,
  day date not null default public.ist_today(),
  class text not null,
  section text not null default '',
  period_no smallint not null,
  subject text not null,
  away_email text not null,
  email text not null check (email = lower(email)),
  set_by text not null,
  created_at timestamptz not null default now(),
  primary key (school_id, day, class, section, period_no)
);
create index class_covers_teacher on public.class_covers (school_id, day, email);
alter table public.staff_away enable row level security;
alter table public.class_covers enable row level security;
revoke all on public.staff_away, public.class_covers from anon, authenticated;

-- Whether check-ins tell who is here today: switched on, late by now, and at
-- least half of those with a lesson have used it.
create function public.ai_checkins_tell(p_school uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.schools s
    where s.id = p_school and s.checkin_enabled and s.lat is not null and s.lng is not null
      and (now() at time zone 'Asia/Kolkata')::time >= coalesce(s.checkin_late_after, '09:00')
  ) and (
    select count(k.email) * 2 >= count(*) and count(*) > 0
    from (
      select distinct t.teacher_email from public.timetable_slots t
      where t.school_id = p_school and t.session_id = public.current_session(p_school) and t.teacher_email is not null
        and t.day_of_week = extract(isodow from public.ist_today())
    ) t left join public.staff_checkins k on k.school_id = p_school and k.email = t.teacher_email and k.day = public.ist_today()
  )
$$;

-- Everyone who could teach today, and whether they are here
create function public.ai_teachers(p_school uuid)
returns table (email text, name text, away boolean, said boolean)
language sql stable security definer set search_path = '' as $$
  select m.email, coalesce(nullif(trim(m.full_name), ''), split_part(m.email, '@', 1)),
    coalesce(a.away, c.tell and not exists (
      select 1 from public.staff_checkins k where k.school_id = p_school and k.email = m.email and k.day = public.ist_today()
    )), a.away is not null
  from public.school_members m
  cross join (select public.ai_checkins_tell(p_school) as tell) c
  left join public.staff_away a on a.school_id = m.school_id and a.email = m.email and a.day = public.ist_today()
  where m.school_id = p_school and (m.role::text = 'teacher' or exists (
    select 1 from public.timetable_slots t
    where t.school_id = p_school and t.session_id = public.current_session(p_school) and t.teacher_email = m.email
  ))
$$;

-- Today's lessons whose teacher is away, and who takes each (null: nobody yet)
create function public.ai_lessons(p_school uuid)
returns table (class text, section text, period_no smallint, subject text, away_email text, cover text)
language sql stable security definer set search_path = '' as $$
  with who as materialized (select * from public.ai_teachers(p_school))
  select t.class, coalesce(t.section, ''), t.period_no, t.subject, t.teacher_email,
    (select c.email from public.class_covers c join who w on w.email = c.email and not w.away
     where c.school_id = p_school and c.day = public.ist_today() and c.class = t.class and c.section = coalesce(t.section, '') and c.period_no = t.period_no)
  from public.timetable_slots t join who a on a.email = t.teacher_email and a.away
  where t.school_id = p_school and t.session_id = public.current_session(p_school)
    and t.day_of_week = extract(isodow from public.ist_today()) and public.is_school_day(p_school, public.ist_today())
$$;

-- Who is free for each lesson, the best first: teaches the subject, then knows
-- the class, then has the fewest lessons today.
create function public.ai_free(p_school uuid)
returns table (class text, section text, period_no smallint, email text, name text, same_subject boolean, same_class boolean, lessons bigint)
language sql stable security definer set search_path = '' as $$
  with slots as materialized (
    select t.* from public.timetable_slots t
    where t.school_id = p_school and t.session_id = public.current_session(p_school) and t.teacher_email is not null
  ),
  today as materialized (
    select s.teacher_email as email, s.period_no from slots s where s.day_of_week = extract(isodow from public.ist_today())
    union all
    select c.email, c.period_no from public.class_covers c where c.school_id = p_school and c.day = public.ist_today()
  )
  select l.class, l.section, l.period_no, w.email, w.name,
    exists (select 1 from slots s where s.teacher_email = w.email and lower(trim(s.subject)) = lower(trim(l.subject))),
    exists (select 1 from slots s where s.teacher_email = w.email and s.class = l.class and (s.section is null or s.section = l.section)),
    (select count(*) from today x where x.email = w.email)
  from public.ai_lessons(p_school) l join public.ai_teachers(p_school) w on not w.away
  where not exists (select 1 from today x where x.email = w.email and x.period_no = l.period_no) or w.email = l.cover
$$;

-- The day for the sheet. pick: who they would ask, nobody twice in a period.
create function public.ai_cover(p_school uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  l record;
  who text;
  busy text[] := '{}'; -- 'period email', as picked so far
  lessons jsonb := '[]';
begin
  if not public.runs_school(p_school) or not public.ai_may(p_school, 'cover') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  for l in
    select x.*, t.name as away, (
      select coalesce(jsonb_agg(jsonb_build_object('email', f.email, 'name', f.name, 'subject', f.same_subject, 'class', f.same_class, 'lessons', f.lessons)
        order by f.same_subject desc, f.same_class desc, f.lessons, f.name), '[]')
      from public.ai_free(p_school) f where f.class = x.class and f.section = x.section and f.period_no = x.period_no
    ) as free
    from public.ai_lessons(p_school) x join public.ai_teachers(p_school) t on t.email = x.away_email
    order by x.period_no, x.class, x.section
  loop
    who := coalesce(l.cover, (
      select f.v ->> 'email' from jsonb_array_elements(l.free) with ordinality f (v, nth)
      where not (l.period_no || ' ' || (f.v ->> 'email')) = any (busy)
      order by (f.v ->> 'subject')::boolean desc, (f.v ->> 'class')::boolean desc,
        (f.v ->> 'lessons')::int + (select count(*) from unnest(busy) b where split_part(b, ' ', 2) = f.v ->> 'email'), f.nth
      limit 1
    ));
    if who is not null then
      busy := busy || (l.period_no || ' ' || who);
    end if;
    lessons := lessons || jsonb_build_object('class', l.class, 'section', l.section, 'title', public.class_text(l.class, l.section), 'period', l.period_no,
      'subject', l.subject, 'away', l.away, 'from', l.away_email, 'cover', l.cover, 'pick', who, 'free', l.free);
  end loop;
  return jsonb_build_object('lessons', lessons,
    'teachers', (select coalesce(jsonb_agg(jsonb_build_object('email', t.email, 'name', t.name, 'away', t.away, 'said', t.said) order by t.away desc, t.name), '[]') from public.ai_teachers(p_school) t),
    'timetable', exists (select 1 from public.timetable_slots t where t.school_id = p_school and t.session_id = public.current_session(p_school) and t.teacher_email is not null));
end
$$;

create function public.ai_away_set(p_school uuid, p_email text, p_away boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.runs_school(p_school) or not public.ai_may(p_school, 'cover') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if p_away is null or not exists (select 1 from public.ai_teachers(p_school) t where t.email = lower(p_email)) then
    raise exception 'no such teacher';
  end if;
  insert into public.staff_away (school_id, email, away, said_by) values (p_school, lower(p_email), p_away, public.current_email())
  on conflict (school_id, email, day) do update set away = excluded.away, said_by = excluded.said_by;
end
$$;

-- p_covers: [{ class, section, period, email }]. Each teacher asked is told.
create function public.ai_cover_set(p_school uuid, p_covers jsonb) returns int
language plpgsql security definer set search_path = '' as $$
declare
  who text := public.current_email();
  nm text;
  c record;
  told jsonb := '[]';
  log_id uuid;
begin
  if not public.runs_school(p_school) or not public.ai_may(p_school, 'cover') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.schools s join public.ai_staff x on x.school_id = s.id and x.status = 'working' and x.role = 'hr'
    where s.id = p_school and s.plan = 'premium'
  ) then
    raise exception 'not hired';
  end if;
  if jsonb_typeof(p_covers) is distinct from 'array' or jsonb_array_length(p_covers) not between 1 and 200 then
    raise exception 'bad list';
  end if;
  perform pg_advisory_xact_lock(hashtext('ai_employee:' || p_school || 'cover'));
  for c in
    select l.*, lower(x ->> 'email') as taker
    from jsonb_array_elements(p_covers) x
    join public.ai_lessons(p_school) l on l.class = x ->> 'class' and l.section = coalesce(x ->> 'section', '') and l.period_no = (x ->> 'period')::int
    order by l.period_no, l.class, l.section
  loop
    continue when c.cover = c.taker; -- as it was
    -- Checked again for each: nobody in two rooms at once
    if not exists (
      select 1 from public.ai_free(p_school) f
      where f.class = c.class and f.section = c.section and f.period_no = c.period_no and f.email = c.taker
    ) then
      raise exception 'not free';
    end if;
    insert into public.class_covers (school_id, class, section, period_no, subject, away_email, email, set_by)
    values (p_school, c.class, c.section, c.period_no, c.subject, c.away_email, c.taker, who)
    on conflict (school_id, day, class, section, period_no) do update
      set email = excluded.email, subject = excluded.subject, away_email = excluded.away_email, set_by = excluded.set_by, created_at = now();
    told := told || jsonb_build_object('email', c.taker, 'what', public.class_text(c.class, c.section) || ', period ' || c.period_no || ' (' || c.subject || ')');
  end loop;
  if told = '[]' then
    raise exception 'done already';
  end if;

  select coalesce(nullif(trim(m.full_name), ''), split_part(m.email, '@', 1)) into nm
  from public.school_members m where m.school_id = p_school and m.email = who;
  insert into public.ai_employee_log (school_id, job, people, students, classes, recipients, approved_by, approved_name)
  select p_school, 'cover', array_agg(x.email order by x.email), '{}', jsonb_agg(jsonb_build_object('email', x.email, 'what', x.what)), jsonb_array_length(told), who, nm
  from (select t ->> 'email' as email, string_agg(t ->> 'what', ' and ') as what from jsonb_array_elements(told) t group by 1) x
  returning id into log_id;
  begin
    perform net.http_post(
      url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/push-message',
      headers := public.push_headers(),
      body := jsonb_build_object('nudge', log_id)
    );
  exception when others then
    null; -- it stays in the log
  end;
  return jsonb_array_length(told);
end
$$;

-- ------------------------------------------------------------ UPI payments ---

-- What is odd about each waiting payment, the worst first. flag: used (the UTR
-- was given before), twice (the same amount came in around then), more (more
-- than they owe); null: nothing odd. owed: all they still have to pay.
create function public.ai_upi_checked(p_school uuid)
returns table (id uuid, student_id uuid, amount numeric, utr text, paid_on date, owed numeric, flag text, other text)
language sql stable security definer set search_path = '' as $$
  select u.id, u.student_id, u.amount, u.utr, u.paid_on, o.owed,
    case when used.x is not null then 'used' when twice.x is not null then 'twice' when u.amount > o.owed + 0.5 then 'more' end,
    coalesce(used.x, twice.x)
  from public.upi_claims u
  cross join lateral (
    select coalesce(sum(b.balance), 0) as owed from public.fee_invoice_balances b where b.student_id = u.student_id and b.balance > 0.009
  ) o
  left join lateral (
    select y.x from (
      select 'receipt ' || p.receipt_no as x from public.fee_payments p
      where p.school_id = p_school and regexp_replace(coalesce(p.reference, ''), '\s', '', 'g') = u.utr and p.status <> 'cancelled'
      union all
      select '' from public.upi_claims c where c.utr = u.utr and c.id <> u.id and c.status <> 'rejected'
    ) y order by y.x desc limit 1
  ) used on true
  left join lateral (
    select y.x from (
      select 'receipt ' || p.receipt_no as x from public.fee_payments p
      where p.student_id = u.student_id and p.amount = u.amount and p.status = 'success' and p.paid_on between u.paid_on - 3 and u.paid_on + 3
      union all
      select 'UTR ' || c.utr from public.upi_claims c
      where c.student_id = u.student_id and c.id <> u.id and c.amount = u.amount and c.status = 'pending' and c.paid_on between u.paid_on - 3 and u.paid_on + 3
    ) y order by y.x limit 1
  ) twice on true
  where u.school_id = p_school and u.status = 'pending'
$$;

create function public.ai_upi(p_school uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.runs_school(p_school) or not public.ai_may(p_school, 'upi') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'name', s.name, 'sub', public.class_text(e.class, e.section), 'amount', u.amount, 'utr', u.utr,
      'on', u.paid_on, 'owed', u.owed, 'flag', u.flag, 'other', u.other) order by u.flag is null, u.paid_on, s.name), '[]')
    from public.ai_upi_checked(p_school) u
    join public.students s on s.id = u.student_id
    left join public.student_enrolments e on e.student_id = s.id and e.session_id = public.current_session(p_school)
  );
end
$$;

-- ------------------------------------------------------------ falling marks ---

-- Down 10 points or more from the exam before, in the subjects both had. An
-- exam is as old as its datesheet says, or its first mark; the last one counts
-- once a day has passed without new marks, for a month.
create function public.ai_fell(p_school uuid)
returns table (student_id uuid, class text, section text, was int, now int)
language sql stable security definer set search_path = '' as $$
  with marks as materialized (
    select r.student_id, e.class, e.section, r.exam, r.subject, r.marks, r.max_marks, r.created_at
    from public.exam_results r
    join public.student_enrolments e on e.student_id = r.student_id and e.session_id = r.session_id and e.status = 'active'
    where r.school_id = p_school and r.session_id = public.current_session(p_school) and r.marks is not null and r.max_marks is not null
  ),
  exams as (
    select m.class, m.exam, max(m.created_at) as entered,
      coalesce((select max(d.exam_date) from public.datesheets d
        where d.school_id = p_school and d.session_id = public.current_session(p_school) and d.class = m.class and lower(trim(d.exam_name)) = lower(trim(m.exam))),
        (min(m.created_at) at time zone 'Asia/Kolkata')::date) as day
    from marks m group by m.class, m.exam
  ),
  two as (
    select x.class, x.exam, x.entered, x.day, lead(x.exam) over w as before, lead(x.day) over w as before_day, row_number() over w as nth
    from exams x window w as (partition by x.class order by x.day desc, x.entered desc)
  )
  select y.student_id, y.class, y.section, y.was, y.now
  from (
    select a.student_id, a.class, a.section, count(*) as subjects,
      round(100 * sum(b.marks) / sum(b.max_marks))::int as was, round(100 * sum(a.marks) / sum(a.max_marks))::int as now
    from two t
    join marks a on a.class = t.class and a.exam = t.exam
    join marks b on b.student_id = a.student_id and b.exam = t.before and lower(trim(b.subject)) = lower(trim(a.subject))
    where t.nth = 1 and t.day - t.before_day >= 7 and t.entered between now() - interval '30 days' and now() - interval '1 day'
    group by a.student_id, a.class, a.section
  ) y
  where y.subjects >= 2 and y.was - y.now >= 10
$$;

-- --------------------------------------------------------------------- jobs ---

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
    ('docs', 'office', 27, 'parents', 'students', 1, false, interval '30 days'),
    -- someone here decides each one: ai_upi, ai_cover
    ('upi', 'accountant', 0, 'upi', 'fees', 2, false, interval '0'),
    ('cover', 'hr', 0, 'cover', 'staff', 1, true, interval '0'),
    ('fell', 'academic', 10, 'parents', 'results', 1, false, interval '60 days')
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
  when 'upi' then
    return query select u.id::text, null::text, u.amount from public.upi_claims u where u.school_id = p_school and u.status = 'pending';
  when 'cover' then
    return query select public.class_text(l.class, l.section) || ', period ' || l.period_no, l.subject, null::numeric from public.ai_lessons(p_school) l where l.cover is null;
  when 'fell' then
    return query select x.student_id::text, public.class_text(x.class, x.section) || ', ' || x.was || '% to ' || x.now || '%', null::numeric from public.ai_fell(p_school) x;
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
  left join public.upi_claims u on j.job = 'upi' and u.id::text = f.id
  left join public.students st on (j.kind = 'parents' or j.job in ('owed', 'away', 'upi')) and st.id::text = coalesce(u.student_id::text, f.id) and st.school_id = p_school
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

create or replace function public.ai_staff_run(p_school uuid, p_job text, p_ids text[], p_body text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  who text := public.current_email();
  kind text;
  nm text;
  ids text[];
  notes jsonb;
  batch uuid;
  log_id uuid;
begin
  if not public.runs_school(p_school) or not public.ai_may(p_school, p_job) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.schools s join public.ai_staff x on x.school_id = s.id and x.status = 'working'
    join public.ai_jobs() j on j.role = x.role
    where s.id = p_school and s.plan = 'premium' and j.job = p_job and j.kind not in ('calls', 'upi', 'cover')
  ) then
    raise exception 'not hired';
  end if;
  -- Two people approving at once: the second finds it done
  perform pg_advisory_xact_lock(hashtext('ai_employee:' || p_school || p_job));
  select j.kind into kind from public.ai_jobs() j where j.job = p_job;
  select array_agg(y.id), jsonb_agg(jsonb_build_object('email', y.id, 'what', y.sub)) into ids, notes
  from public.ai_people(p_school, p_job) y where y.id = any (p_ids);
  if ids is null then
    raise exception 'done already';
  end if;
  if kind = 'parents' then
    batch := public.send_bulk_message(p_school, ids::uuid[], p_body);
  elsif kind = 'visitors' then
    update public.visitors v set out_at = now() where v.school_id = p_school and v.id::text = any (ids) and v.out_at is null;
  end if;

  select coalesce(nullif(trim(m.full_name), ''), split_part(m.email, '@', 1)) into nm
  from public.school_members m where m.school_id = p_school and m.email = who;
  insert into public.ai_employee_log (school_id, job, people, students, classes, recipients, batch_id, approved_by, approved_name)
  values (p_school, p_job, ids, case when kind = 'parents' then ids::uuid[] else '{}' end, case when kind = 'staff' then notes else '[]' end,
    cardinality(ids), batch, who, nm)
  returning ai_employee_log.id into log_id;

  if kind = 'staff' then
    begin
      perform net.http_post(
        url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/push-message',
        headers := public.push_headers(),
        body := jsonb_build_object('nudge', log_id)
      );
    exception when others then
      null; -- it stays in the log
    end;
  end if;
  return jsonb_build_object('count', cardinality(ids), 'batch', batch);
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
      union all
      -- UPI payments people decided on, a row for each day
      select md5('upi' || (u.decided_at at time zone 'Asia/Kolkata')::date)::uuid, 'upi', max(u.decided_at), count(*), count(*) filter (where u.status = 'confirmed'),
        string_agg(distinct coalesce(nullif(trim(m.full_name), ''), split_part(u.decided_by, '@', 1)), ', '), (array_agg(u.student_id::text order by u.decided_at))[1:3]
      from public.upi_claims u
      join public.ai_staff x on x.school_id = u.school_id and x.role = 'accountant' and x.status = 'working' and u.decided_at >= x.started_at
      left join public.school_members m on m.school_id = u.school_id and m.email = lower(u.decided_by)
      where p_role = 'accountant' and u.school_id = p_school and u.decided_at is not null and public.ai_may(p_school, 'upi')
        and u.decided_at > least(month_start, now() - interval '60 days')
      group by (u.decided_at at time zone 'Asia/Kolkata')::date
    ),
    -- What came of it, one row per person it worked for
    results as materialized (
      select distinct l.id, l.at, 'replied' as what, m.student_id::text as who, null::uuid as payment, null::numeric as amount
      from logs l join public.messages m on m.school_id = p_school and m.student_id = any (l.students)
      where l.job in ('absent', 'stops', 'docs', 'low', 'fell') and m.from_parent and m.created_at between l.at and l.at + interval '7 days'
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
        'called', (select coalesce(sum(n), 0) from calls where at >= month_start and job <> 'upi'),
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
            left join public.school_members m on l.kind in ('staff', 'cover') and m.school_id = p_school and m.email = w.id
            where w.ord <= 3
          ) z where z.name is not null
        ) n
        union all
        select k.at, jsonb_build_object('id', k.id, 'job', k.job, 'count', k.n, 'by', k.by, 'at', k.at, 'good', k.good, 'names', (
          select coalesce(jsonb_agg(coalesce(st.name, a.name) order by w.ord), '[]')
          from unnest(k.people) with ordinality w (id, ord)
          left join public.students st on k.job in ('owed', 'away', 'upi') and st.id::text = w.id and st.school_id = p_school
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
    ('cover', 'Extra class today', 'Please take ', true, '/?go=timetable'),
    ('wishes', 'Happy birthday!', 'Best wishes from everyone at ' || school, false, '/')
  ) w (job, title, words, names, go) on w.job = l.job;
end
$$;

-- -------------------------------------------------------------- the stories ---

-- What ai_report's figures leave out: what is new, and what the drawings show.
-- Checks nobody: ai_brief and owner_brief do.
create function public.ai_day(p_school uuid, p_role text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  d date := public.ist_today();
  ses uuid := public.current_session(p_school);
  r jsonb;
begin
  case p_role
  when 'receptionist' then
    select jsonb_build_object(
      'wrote', count(*) filter (where x.wrote),
      'waiting', count(*) filter (where x.from_parent),
      'away', (select count(*) from public.attendance a where a.school_id = p_school and a.day = d and a.status = 'absent'))
    into r
    from (
      select distinct on (m.student_id) m.from_parent,
        exists (select 1 from public.messages y where y.student_id = m.student_id and y.from_parent and (y.created_at at time zone 'Asia/Kolkata')::date = d - 1) as wrote
      from public.messages m where m.school_id = p_school and m.created_at > now() - interval '14 days'
      order by m.student_id, m.created_at desc
    ) x;
  when 'accountant' then
    select jsonb_build_object('week', jsonb_agg(jsonb_build_object('day', w.day, 'n', (
      select coalesce(round(sum(p.amount)), 0) from public.fee_payments p where p.school_id = p_school and p.status = 'success' and p.paid_on = w.day
    )) order by w.day))
    into r from (select d - g as day from generate_series(0, 6) g) w;
    r := r || (select jsonb_build_object('upi', jsonb_build_object('n', count(*), 'sum', coalesce(round(sum(u.amount)), 0), 'odd', count(u.flag))) from public.ai_upi_checked(p_school) u);
  when 'hr' then
    -- The last day someone checked in: minutes after midnight
    select jsonb_build_object('day', k.day, 'in', jsonb_agg(extract(epoch from (k.in_at at time zone 'Asia/Kolkata')::time)::int / 60 order by k.in_at),
      'of', (select count(*) from public.school_members m where m.school_id = p_school and m.role::text <> 'owner'),
      'late', (select extract(epoch from coalesce(s.checkin_late_after, '09:00'))::int / 60 from public.schools s where s.id = p_school))
    into r
    from public.staff_checkins k
    where k.school_id = p_school and k.day = (select max(x.day) from public.staff_checkins x where x.school_id = p_school and x.day > d - 5)
    group by k.day;
    r := coalesce(r, '{}') || jsonb_build_object(
      'open', (select count(*) from public.ai_lessons(p_school) l where l.cover is null),
      'birthdays', (select count(*) from public.employees x where x.school_id = p_school and x.status = 'active' and to_char(x.dob, 'MMDD') = to_char(d, 'MMDD')));
  when 'admissions' then
    select jsonb_build_object(
      'new', (select count(*) from public.admissions a where a.school_id = p_school and a.source is distinct from 'Canvassing' and a.created_at > now() - interval '7 days'),
      'classes', coalesce(jsonb_agg(jsonb_build_object('name', g.label, 'n', t.n, 'of', g.seats) order by g.sort, g.label), '[]'))
    into r
    from public.school_grades g cross join lateral (
      select count(*) as n from public.student_enrolments e where e.school_id = p_school and e.session_id = ses and e.status = 'active' and e.class = g.code
    ) t where g.school_id = p_school and g.seats > 0;
  when 'academic' then
    select jsonb_build_object('days', coalesce(jsonb_agg(jsonb_build_object('day', y.day, 'n', y.n, 'of', y.total) order by y.day), '[]'))
    into r
    from (
      select a.day, count(*) filter (where a.status in ('present', 'late')) as n, count(*) as total
      from public.attendance a where a.school_id = p_school and a.day between d - 14 and d
      group by a.day order by a.day desc limit 6
    ) y;
    r := r || (
      select jsonb_build_object('fell', count(*), 'falls', coalesce(jsonb_agg(jsonb_build_object('name', z.name, 'was', z.was, 'now', z.now) order by z.nth) filter (where z.nth <= 5), '[]'))
      from (
        select s.name, f.was, f.now, row_number() over (order by f.was - f.now desc, s.name) as nth
        from public.ai_fell(p_school) f join public.students s on s.id = f.student_id
      ) z
    );
  when 'transport' then
    select jsonb_build_object('ends', coalesce(jsonb_agg(jsonb_build_object('bus', z.number, 'paper', z.paper, 'until', z.until) order by z.until, z.number) filter (where z.nth <= 4), '[]'), 'ending', count(*))
    into r
    from (
      select b.number, p.paper, p.until, row_number() over (order by p.until, b.number) as nth
      from public.buses b
      cross join lateral (values
        ('Insurance', b.insurance_until), ('Fitness', b.fitness_until), ('Pollution', b.puc_until), ('Permit', b.permit_until),
        ('Road tax', b.tax_until), ('Fire extinguisher', b.extinguisher_until), ('Licence', b.licence_until)
      ) p (paper, until)
      where b.school_id = p_school and b.status <> 'retired' and p.until <= d + 30
    ) z;
  when 'sales' then
    select jsonb_build_object('called', count(*))
    into r from public.ai_calls k where k.school_id = p_school and k.job in ('calls', 'canvass') and k.day > d - 7;
  when 'office' then
    select jsonb_build_object('fresh', count(*)) into r from public.cbse_circulars c where c.issued_on > d - 7;
  else
    r := '{}';
  end case;
  return coalesce(r, '{}');
end
$$;

-- Everyone at work (or one of them) with their report and their day. Nothing
-- from what this person may not see.
create function public.ai_brief(p_school uuid, p_role text default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  x record;
  rep jsonb;
  list jsonb := '[]';
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  for x in
    select a.role from public.ai_staff a join public.ai_roles r on r.role = a.role join public.schools s on s.id = a.school_id
    where a.school_id = p_school and a.status = 'working' and s.plan = 'premium' and (p_role is null or a.role = p_role)
    order by r.at
  loop
    rep := public.ai_report(p_school, x.role);
    if jsonb_array_length(rep -> 'figures') > 0 then
      rep := rep || public.ai_day(p_school, x.role);
      if x.role = 'academic' and not public.can_wide(p_school, 'results', 1) then
        rep := rep - 'fell' - 'falls';
      end if;
    end if;
    list := list || (rep || jsonb_build_object('role', x.role));
  end loop;
  return list;
end
$$;

-- -------------------------------------------------------- the 8 am notification ---

-- One line from the AI staff for a school's owner; null when there is nothing
create function public.owner_brief(p_school uuid) returns text
language sql stable security definer set search_path = '' as $$
  with here as (
    select a.role from public.ai_staff a join public.schools s on s.id = a.school_id
    where a.school_id = p_school and a.status = 'working' and s.plan = 'premium'
  ),
  paid as (
    select round(sum(p.amount)) as n from public.fee_payments p
    where p.school_id = p_school and p.status = 'success' and p.paid_on = public.ist_today() - 1 and exists (select 1 from here where role = 'accountant')
  ),
  words (at, jobs, one, many) as (values
    (2, array['upi'], 'UPI payment to check', 'UPI payments to check'),
    (3, array['papers'], 'bus needs papers', 'buses need papers'),
    (4, array['fell'], 'child’s marks fell', 'children’s marks fell'),
    (5, array['enquiries'], 'enquiry to follow up', 'enquiries to follow up'),
    (6, array['calls', 'canvass', 'owed', 'away'], 'call to make', 'calls to make'),
    (7, array['fees'], 'fee reminder ready', 'fee reminders ready')
  ),
  parts as (
    select 1 as at, '₹' || to_char(n, 'FM99,99,99,999') || ' came in yesterday' as line from paid where n > 0
    union all
    select w.at, c.n || ' ' || case when c.n = 1 then w.one else w.many end
    from words w cross join lateral (
      select count(*) as n from public.ai_jobs() j join here h on h.role = j.role cross join lateral public.ai_people(p_school, j.job) p
      where j.job = any (w.jobs)
    ) c where c.n > 0
  )
  select string_agg(y.line, ' · ' order by y.at) from (select * from parts order by at limit 3) y
$$;

-- The 8 am "Waiting for you today" of a school's owner starts with their line.
-- Everything else is as it was.
alter function public.daily_push(text) rename to daily_push_slots;
create function public.daily_push(p_slot text)
returns table (sub_endpoint text, sub_p256dh text, sub_auth text, title text, body text, url text, platform text)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  d date := public.ist_today();
  fresh boolean := false;
begin
  if p_slot <> 'todo' then
    return query select * from public.daily_push_slots(p_slot);
    return;
  end if;
  -- Once a day, whatever the other part does
  if (now() at time zone 'Asia/Kolkata')::time between '07:55' and '10:00' then
    insert into public.push_runs (slot, day) values ('brief', d) on conflict do nothing;
    fresh := found;
  end if;
  return query
  with b as materialized (
    select distinct on (s.endpoint) s.*, o.line
    from (
      select x.school_id, public.owner_brief(x.school_id) as line
      from (select distinct a.school_id from public.ai_staff a join public.schools c on c.id = a.school_id
        where fresh and a.status = 'working' and c.plan = 'premium' and public.is_school_day(a.school_id, d)) x
    ) o
    join public.school_members m on m.school_id = o.school_id and m.role::text = 'owner'
    join public.staff_devices() s on s.email = m.email
    where o.line is not null
    order by s.endpoint, o.school_id
  ),
  t as materialized (select x.*, row_number() over (partition by x.sub_endpoint) as nth from public.daily_push_slots('todo') x)
  select coalesce(b.endpoint, t.sub_endpoint), coalesce(b.p256dh, t.sub_p256dh), coalesce(b.auth, t.sub_auth),
    case when b.line is null then t.title else 'Morning brief' end,
    left(concat_ws(' · ', b.line, t.body), 180),
    -- An app from before the stories opens the AI staff
    case when b.line is null then t.url else '/?go=ai-employee&brief=1' end,
    coalesce(b.platform, t.platform)
  from t full join b on b.endpoint = t.sub_endpoint and t.nth = 1;
end
$$;

revoke all on function public.ai_checkins_tell(uuid), public.ai_teachers(uuid), public.ai_lessons(uuid), public.ai_free(uuid), public.ai_upi_checked(uuid), public.ai_fell(uuid),
  public.ai_day(uuid, text), public.owner_brief(uuid), public.daily_push(text) from public, anon, authenticated;
revoke all on function public.ai_cover(uuid), public.ai_away_set(uuid, text, boolean), public.ai_cover_set(uuid, jsonb), public.ai_upi(uuid), public.ai_brief(uuid, text) from public, anon;
grant execute on function public.ai_cover(uuid), public.ai_away_set(uuid, text, boolean), public.ai_cover_set(uuid, jsonb), public.ai_upi(uuid), public.ai_brief(uuid, text) to authenticated;
grant execute on function public.daily_push(text) to service_role;
