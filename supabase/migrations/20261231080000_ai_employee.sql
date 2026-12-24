-- The school's AI employee: the owner names her, and she gets work ready for
-- the people who run the school (owner, admins, principal). Nothing goes out
-- until one of them approves it. Premium schools; others see how much is
-- waiting. Demi still answers questions.
--
--   fees        parents of students whose fees are over 15 days late: a
--               message, not to the same child within 7 days, nor while a UPI
--               payment of theirs waits to be checked. Owners, admins.
--   absent      parents of today's absent children who haven't written: a
--               message asking why, once a day. Owners, admins.
--   attendance  class teachers whose class isn't marked by 9 am: a
--               notification, at most every two hours. The principal too.

alter table public.schools add column ai_name text
  constraint schools_ai_name check (ai_name ~ '^[^[:cntrl:][:digit:]<>@/:]{2,20}$');

-- A policy change on the table isn't needed: only this sets the name.
create function public.name_ai_employee(p_school uuid, p_name text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  n text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if not public.is_owner(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  update public.schools set ai_name = n where id = p_school;
  return n;
end
$$;

-- What was approved, by whom, and for which students (so nobody is asked twice)
create table public.ai_employee_log (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  job text not null check (job in ('fees', 'absent', 'attendance')),
  students uuid[] not null default '{}',
  classes jsonb not null default '[]',
  recipients int not null,
  batch_id uuid references public.message_batches (id) on delete set null,
  approved_by text not null,
  approved_name text not null,
  pushed_at timestamptz,
  created_at timestamptz not null default now()
);
create index ai_employee_log_school on public.ai_employee_log (school_id, created_at desc);
alter table public.ai_employee_log enable row level security;
revoke all on public.ai_employee_log from anon, authenticated;

create function public.runs_school(p_school uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_school_admin(p_school) or public.is_principal(p_school)
$$;

-- Who each message is for, now. Internal: the two functions below check who's asking.
create function public.ai_employee_students(p_school uuid, p_job text)
returns table (student_id uuid, rupees numeric)
language sql stable security definer set search_path = '' as $$
  select b.student_id, sum(b.balance)
  from public.fee_invoice_balances b
  join public.student_enrolments e
    on e.student_id = b.student_id and e.session_id = public.current_session(p_school) and e.status = 'active'
  where p_job = 'fees' and b.school_id = p_school and b.balance > 0.009 and b.due_date < public.ist_today() - 15
    and not exists (select 1 from public.upi_claims u where u.student_id = b.student_id and u.status = 'pending')
    and not exists (
      select 1 from public.ai_employee_log l
      where l.school_id = p_school and l.job = 'fees' and l.created_at > now() - interval '7 days' and b.student_id = any (l.students)
    )
  group by b.student_id
  union all
  select a.student_id, null
  from public.attendance a
  where p_job = 'absent' and a.school_id = p_school and a.day = public.ist_today() and a.status = 'absent'
    and public.is_school_day(p_school, a.day)
    and not exists (
      select 1 from public.messages m
      where m.student_id = a.student_id and m.from_parent and m.created_at > now() - interval '24 hours'
    )
    and not exists (
      select 1 from public.ai_employee_log l
      where l.school_id = p_school and l.job = 'absent' and (l.created_at at time zone 'Asia/Kolkata')::date = a.day
        and a.student_id = any (l.students)
    )
$$;

-- Classes not marked, that have a class teacher to remind.
create function public.ai_employee_classes(p_school uuid)
returns table (class text, section text, email text, teacher text)
language sql stable security definer set search_path = '' as $$
  select c.class, c.section, m.email, coalesce(nullif(trim(m.full_name), ''), split_part(m.email, '@', 1))
  from public.unmarked_classes(public.ist_today()) c
  join public.teacher_classes t
    on t.school_id = c.school_id and t.session_id = c.session_id and t.is_class_teacher
   and t.class = c.class and (t.section is null or t.section = c.section)
  join public.school_members m on m.school_id = c.school_id and m.email = t.email
  where c.school_id = p_school and public.is_school_day(p_school, public.ist_today())
    and (now() at time zone 'Asia/Kolkata')::time >= '09:00'
    and not exists (
      select 1 from public.ai_employee_log l
      where l.school_id = p_school and l.job = 'attendance' and l.created_at > now() - interval '2 hours'
    )
$$;

-- What she has ready for this person, and what was done lately.
create function public.ai_employee_jobs(p_school uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  s public.schools;
  sends boolean := public.is_school_admin(p_school);
  jobs jsonb;
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into s from public.schools where id = p_school;

  with found as (
    select j.job, j.at, x.student_id, x.rupees
    from (values ('fees', 1), ('absent', 2)) j (job, at)
    cross join lateral public.ai_employee_students(p_school, j.job) x
    where sends and public.can_wide(p_school, case j.job when 'fees' then 'fees' else 'attendance' end, 1)
  ),
  messages as (
    select f.at, jsonb_build_object('job', f.job, 'count', count(*), 'rupees', round(sum(f.rupees)),
      'students', jsonb_agg(jsonb_build_object('id', f.student_id, 'name', st.name, 'class', public.class_text(e.class, e.section), 'rupees', round(f.rupees))
        order by f.rupees desc nulls last, st.name)) as job
    from found f
    join public.students st on st.id = f.student_id
    left join public.student_enrolments e on e.student_id = f.student_id and e.session_id = public.current_session(p_school)
    group by f.at, f.job
  ),
  nudge as (
    select 3 as at, jsonb_build_object('job', 'attendance', 'count', count(distinct (c.class, c.section)),
      'classes', jsonb_agg(jsonb_build_object('class', public.class_text(c.class, c.section), 'teacher', c.teacher) order by c.class, c.section)) as job
    from public.ai_employee_classes(p_school) c
    where public.can_wide(p_school, 'attendance', 1)
    having count(*) > 0
  )
  select coalesce(jsonb_agg(a.job order by a.at), '[]') into jobs from (select * from messages union all select * from nudge) a;

  if s.plan is distinct from 'premium' then
    -- How much is waiting, not who
    return jsonb_build_object('premium', false, 'done', '[]'::jsonb,
      'jobs', (select coalesce(jsonb_agg(j - 'students' - 'classes'), '[]') from jsonb_array_elements(jobs) j));
  end if;
  return jsonb_build_object('premium', true, 'jobs', jobs, 'done', (
    select coalesce(jsonb_agg(jsonb_build_object('job', l.job, 'count', l.recipients, 'by', l.approved_name, 'at', l.created_at) order by l.created_at desc), '[]')
    from (
      select * from public.ai_employee_log x
      where x.school_id = p_school and (sends or x.job = 'attendance')
      order by x.created_at desc limit 5
    ) l
  ));
end
$$;

-- Approved: does the job, for whoever it still applies to. Returns how many,
-- and the message batch for the app to announce.
create function public.ai_employee_run(p_school uuid, p_job text, p_students uuid[] default null, p_body text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  who text := public.current_email();
  nm text;
  ids uuid[];
  kl jsonb;
  batch uuid;
  n int;
  id uuid;
begin
  if not public.runs_school(p_school) or (p_job <> 'attendance' and not public.is_school_admin(p_school))
    or not public.can_wide(p_school, case p_job when 'fees' then 'fees' else 'attendance' end, 1) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if (select s.plan from public.schools s where s.id = p_school) is distinct from 'premium' then
    raise exception 'premium';
  end if;
  -- Two people approving at once: the second finds it done
  perform pg_advisory_xact_lock(hashtext('ai_employee:' || p_school || p_job));
  select coalesce(nullif(trim(m.full_name), ''), split_part(m.email, '@', 1)) into nm
  from public.school_members m where m.school_id = p_school and m.email = who;

  if p_job = 'attendance' then
    select count(distinct (c.class, c.section)), jsonb_agg(jsonb_build_object('class', c.class, 'section', c.section, 'email', c.email))
    into n, kl from public.ai_employee_classes(p_school) c;
  elsif p_job in ('fees', 'absent') then
    select array_agg(x.student_id) into ids
    from public.ai_employee_students(p_school, p_job) x where x.student_id = any (p_students);
    n := coalesce(cardinality(ids), 0);
  else
    raise exception 'bad job';
  end if;
  if n = 0 then
    raise exception 'done already';
  end if;
  if ids is not null then
    batch := public.send_bulk_message(p_school, ids, p_body);
  end if;

  insert into public.ai_employee_log (school_id, job, students, classes, recipients, batch_id, approved_by, approved_name)
  values (p_school, p_job, coalesce(ids, '{}'), coalesce(kl, '[]'), n, batch, who, nm)
  returning ai_employee_log.id into id;

  if p_job = 'attendance' then
    begin
      perform net.http_post(
        url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/push-message',
        headers := public.push_headers(),
        body := jsonb_build_object('nudge', id)
      );
    exception when others then
      null; -- it stays in the log; the teachers get their usual reminders
    end;
  end if;
  return jsonb_build_object('count', n, 'batch', batch);
end
$$;

-- The class teachers' devices for one approved reminder, once, while it is new.
create function public.nudge_push(p_log uuid)
returns table (sub_endpoint text, sub_p256dh text, sub_auth text, title text, body text, url text, platform text)
language plpgsql security definer set search_path = '' as $$
declare
  l public.ai_employee_log;
begin
  update public.ai_employee_log x set pushed_at = now()
  where x.id = p_log and x.job = 'attendance' and x.pushed_at is null and x.created_at > now() - interval '10 minutes'
  returning * into l;
  if l.id is null then
    return;
  end if;
  return query
  with todo as (
    select lower(c ->> 'email') as email, string_agg(public.class_text(c ->> 'class', c ->> 'section'), ', ' order by c ->> 'class', c ->> 'section') as list
    from jsonb_array_elements(l.classes) c group by 1
  )
  select d.endpoint, d.p256dh, d.auth, 'Attendance'::text, left('Please mark attendance for ' || t.list, 180), '/?go=attendance'::text, d.platform
  from todo t join public.staff_devices() d on d.email = t.email;
end
$$;

revoke execute on function public.name_ai_employee(uuid, text), public.ai_employee_jobs(uuid), public.ai_employee_run(uuid, text, uuid[], text), public.runs_school(uuid) from public, anon;
grant execute on function public.name_ai_employee(uuid, text), public.ai_employee_jobs(uuid), public.ai_employee_run(uuid, text, uuid[], text), public.runs_school(uuid) to authenticated;
revoke execute on function public.ai_employee_students(uuid, text), public.ai_employee_classes(uuid), public.nudge_push(uuid) from public, anon, authenticated;
grant execute on function public.nudge_push(uuid) to service_role;
