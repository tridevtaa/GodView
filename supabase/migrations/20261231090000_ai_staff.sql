-- AI staff to hire: seven roles, each with a monthly price and its own work,
-- in place of the one AI employee who did everything
-- (20261231080000_ai_employee.sql). She is the Receptionist now.
--
-- An owner asks (ai_hire). Godview is told, collects the payment outside the
-- app and switches them on from /admin (admin_ai_start). Only then do they
-- work, at Premium schools; nothing they get ready goes out until someone who
-- runs the school approves it (ai_staff_run).

create table public.ai_roles (
  role text primary key,
  at int not null,
  title text not null,
  price int not null check (price > 0), -- rupees a month
  name text not null -- until the owner picks another
);
alter table public.ai_roles enable row level security;
revoke all on public.ai_roles from anon, authenticated;
insert into public.ai_roles values
  ('receptionist', 1, 'Receptionist', 2000, 'Tara'),
  ('accountant', 2, 'Accountant', 3000, 'Arjun'),
  ('hr', 3, 'HR manager', 3000, 'Meera'),
  ('admissions', 4, 'Admissions officer', 3000, 'Kavya'),
  ('academic', 5, 'Academic coordinator', 2500, 'Dev'),
  ('exam', 6, 'Exam coordinator', 2500, 'Ira'),
  ('relations', 7, 'Parent relations officer', 2000, 'Riya');

create table public.ai_staff (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  role text not null references public.ai_roles (role),
  name text not null check (name ~ '^[^[:cntrl:][:digit:]<>@/:]{2,20}$'),
  price int not null, -- what was agreed, whatever the list says later
  status text not null default 'asked' check (status in ('asked', 'working', 'ended')),
  told text, -- the last status someone was notified of
  asked_by text not null,
  asked_at timestamptz not null default now(),
  started_at timestamptz,
  ended_at timestamptz
);
create unique index ai_staff_one on public.ai_staff (school_id, role) where status <> 'ended';
alter table public.ai_staff enable row level security;
revoke all on public.ai_staff from anon, authenticated;

-- ------------------------------------------------------- hiring, letting go ---

-- Tells Godview about a request or a goodbye, and the owners about a start.
create function public.push_ai_hire() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(
    url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/push-message',
    headers := public.push_headers(),
    body := jsonb_build_object('hire', new.id)
  );
  return null;
exception when others then
  return null; -- a notification must never stop the hire itself
end
$$;
create trigger ai_staff_asked after insert on public.ai_staff for each row execute function public.push_ai_hire();
create trigger ai_staff_moved after update of status on public.ai_staff
for each row when (old.status is distinct from new.status) execute function public.push_ai_hire();

create function public.hire_push(p_hire uuid)
returns table (sub_endpoint text, sub_p256dh text, sub_auth text, title text, body text, url text, platform text)
language plpgsql security definer set search_path = '' as $$
declare
  h public.ai_staff;
  r public.ai_roles;
  school text;
begin
  update public.ai_staff x set told = x.status where x.id = p_hire and x.told is distinct from x.status returning * into h;
  if h.id is null then
    return;
  end if;
  select * into r from public.ai_roles x where x.role = h.role;
  select s.name into school from public.schools s where s.id = h.school_id;
  if h.status = 'working' then
    return query
    select d.endpoint, d.p256dh, d.auth, h.name || ' has started', 'Your AI ' || r.title || ' is at work', '/?go=ai-employee'::text, d.platform
    from public.staff_devices() d
    join public.school_members m on lower(m.email) = d.email and m.school_id = h.school_id and m.role::text = 'owner';
  else
    return query
    select d.endpoint, d.p256dh, d.auth,
      case when h.status = 'asked' then 'New hire request' else 'AI staff let go' end,
      left(school || case when h.status = 'asked' then ' wants an AI ' || r.title || ' at ₹' || to_char(h.price, 'FM99,999') || '/month' else ' let go of ' || h.name || ', AI ' || r.title end, 180),
      '/admin'::text, d.platform
    from public.staff_devices() d
    join public.godview_admins a on a.email = d.email;
  end if;
end
$$;

-- p_price: what the owner saw and agreed to.
create function public.ai_hire(p_school uuid, p_role text, p_name text, p_price int) returns void
language plpgsql security definer set search_path = '' as $$
declare
  r public.ai_roles;
  n text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if not public.is_owner(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into r from public.ai_roles x where x.role = p_role;
  if r.role is null then
    raise exception 'bad role';
  end if;
  if p_price is distinct from r.price then
    raise exception 'price changed';
  end if;
  insert into public.ai_staff (school_id, role, name, price, asked_by)
  values (p_school, r.role, n, r.price, public.current_email())
  on conflict (school_id, role) where status <> 'ended' do nothing;
  if p_role = 'receptionist' then
    update public.schools set ai_name = n where id = p_school;
  end if;
end
$$;

create function public.ai_rename(p_school uuid, p_role text, p_name text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  n text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if not public.is_owner(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  update public.ai_staff set name = n where school_id = p_school and role = p_role and status <> 'ended';
  if p_role = 'receptionist' then
    update public.schools set ai_name = n where id = p_school;
  end if;
  return n;
end
$$;

-- As the app before this one names her
create or replace function public.name_ai_employee(p_school uuid, p_name text) returns text
language sql security definer set search_path = '' as $$
  select public.ai_rename(p_school, 'receptionist', p_name)
$$;

-- A request is taken back; someone at work stops now, and Godview hears.
create function public.ai_let_go(p_school uuid, p_role text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_owner(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  delete from public.ai_staff where school_id = p_school and role = p_role and status = 'asked';
  update public.ai_staff set status = 'ended', ended_at = now() where school_id = p_school and role = p_role and status = 'working';
end
$$;

-- Godview admins: who is asked for and at work, everywhere.
create function public.admin_ai_staff()
returns table (school_id uuid, school text, plan text, role text, title text, name text, price int, status text, asked_by text, asked_at timestamptz, started_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  return query
  select s.id, s.name, s.plan, r.role, r.title, x.name, x.price, x.status, x.asked_by, x.asked_at, x.started_at
  from public.ai_staff x
  join public.schools s on s.id = x.school_id
  join public.ai_roles r on r.role = x.role
  where x.status <> 'ended'
  order by x.status, x.asked_at, r.at;
end
$$;

-- p_on: starts them (asked for or not), else stops them or turns a request down.
create function public.admin_ai_set(p_school uuid, p_role text, p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  if not p_on then
    delete from public.ai_staff where school_id = p_school and role = p_role and status = 'asked';
    update public.ai_staff set status = 'ended', ended_at = now() where school_id = p_school and role = p_role and status = 'working';
    return;
  end if;
  update public.ai_staff set status = 'working', started_at = now() where school_id = p_school and role = p_role and status = 'asked';
  if not found then
    insert into public.ai_staff (school_id, role, name, price, status, asked_by, started_at)
    select p_school, r.role, coalesce(case when r.role = 'receptionist' then (select s.ai_name from public.schools s where s.id = p_school) end, r.name),
      r.price, 'working', public.current_email(), now()
    from public.ai_roles r where r.role = p_role
    on conflict (school_id, role) where status <> 'ended' do nothing;
  end if;
end
$$;

-- ------------------------------------------------------------------ the work ---

-- kind: who it reaches (parents: a message in the app; staff: a notification;
-- families: WhatsApp, opened by hand; visitors: signs them out). lead: the
-- principal may approve it too. gap: not the same person again within this.
create function public.ai_jobs()
returns table (job text, role text, at int, kind text, area text, level int, lead boolean, gap interval)
language sql immutable set search_path = '' as $$
  values
    ('absent', 'receptionist', 1, 'parents', 'attendance', 1, false, interval '20 hours'),
    ('visitors', 'receptionist', 2, 'visitors', 'admissions', 2, false, interval '0'),
    ('fees', 'accountant', 3, 'parents', 'fees', 1, false, interval '7 days'),
    ('due', 'accountant', 4, 'parents', 'fees', 1, false, interval '14 days'),
    ('checkin', 'hr', 5, 'staff', 'staff', 1, false, interval '20 hours'),
    ('wishes', 'hr', 6, 'staff', 'staff', 1, false, interval '20 hours'),
    ('enquiries', 'admissions', 7, 'families', 'admissions', 1, false, interval '3 days'),
    ('welcome', 'admissions', 8, 'parents', 'admissions', 1, false, interval '60 days'),
    ('attendance', 'academic', 9, 'staff', 'attendance', 1, true, interval '2 hours'),
    ('homework', 'academic', 10, 'staff', 'attendance', 1, true, interval '20 hours'),
    ('exams', 'exam', 11, 'parents', 'results', 1, false, interval '7 days'),
    ('marks', 'exam', 12, 'staff', 'results', 1, true, interval '3 days'),
    ('birthdays', 'relations', 13, 'parents', 'students', 1, false, interval '20 hours'),
    ('replies', 'relations', 14, 'staff', 'students', 1, true, interval '20 hours')
$$;

alter table public.ai_employee_log
  drop constraint ai_employee_log_job_check,
  add column people text[] not null default '{}'; -- student, visitor or enquiry ids, or staff emails
update public.ai_employee_log set people = students::text[];

-- Who has a class: its class teachers.
create function public.ai_class_teachers(p_school uuid)
returns table (class text, section text, email text)
language sql stable security definer set search_path = '' as $$
  select c.class, c.section, t.email
  from (
    select distinct e.class, coalesce(e.section, '') as section
    from public.student_enrolments e
    where e.school_id = p_school and e.session_id = public.current_session(p_school) and e.status = 'active'
  ) c
  join public.teacher_classes t
    on t.school_id = p_school and t.session_id = public.current_session(p_school) and t.is_class_teacher
   and t.class = c.class and (t.section is null or t.section = c.section)
$$;

-- Everyone one job is about, now, before leaving out those just contacted.
create function public.ai_found(p_school uuid, p_job text)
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
  else
    return;
  end case;
end
$$;

create function public.role_words(p_role text) returns text
language sql immutable set search_path = '' as $$
  select upper(left(p_role, 1)) || replace(substr(p_role, 2), '_', ' ')
$$;

-- The same, with names, for the people not contacted within the job's gap.
create function public.ai_people(p_school uuid, p_job text)
returns table (id text, name text, sub text, rupees numeric, phone text)
language sql stable security definer set search_path = '' as $$
  select f.id,
    coalesce(st.name, v.name, a.name, nullif(trim(m.full_name), ''), split_part(f.id, '@', 1)),
    coalesce(f.sub, public.class_text(e.class, e.section)), round(f.rupees),
    coalesce(nullif(trim(a.parent_phone), ''), nullif(trim(a.mother_phone), ''))
  from public.ai_jobs() j
  cross join lateral public.ai_found(p_school, j.job) f
  left join public.students st on j.kind = 'parents' and st.id::text = f.id and st.school_id = p_school
  left join public.student_enrolments e on j.kind = 'parents' and e.student_id = st.id and e.session_id = public.current_session(p_school)
  left join public.visitors v on j.kind = 'visitors' and v.id::text = f.id
  left join public.admissions a on j.kind = 'families' and a.id::text = f.id
  left join public.school_members m on j.kind = 'staff' and m.school_id = p_school and m.email = f.id
  where j.job = p_job and not exists (
    select 1 from public.ai_employee_log l
    where l.school_id = p_school and l.job = p_job and l.created_at > now() - j.gap and f.id = any (l.people)
  )
$$;

create function public.ai_may(p_school uuid, p_job text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.ai_jobs() j
    where j.job = p_job and (public.is_school_admin(p_school) or (j.lead and public.is_principal(p_school)))
      and public.can_wide(p_school, j.area, j.level)
  )
$$;

-- The staff there are to hire, who works here, what they have ready for this
-- person, and what was approved lately.
create or replace function public.ai_employee_jobs(p_school uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  s public.schools;
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into s from public.schools where id = p_school;
  return jsonb_build_object(
    'premium', s.plan is not distinct from 'premium',
    'staff', (
      select jsonb_agg(jsonb_build_object('role', r.role, 'title', r.title, 'price', coalesce(x.price, r.price), 'status', x.status,
        'name', coalesce(x.name, case when r.role = 'receptionist' then s.ai_name end, r.name)) order by r.at)
      from public.ai_roles r
      left join public.ai_staff x on x.role = r.role and x.school_id = p_school and x.status <> 'ended'
    ),
    'jobs', (
      select coalesce(jsonb_agg(jsonb_build_object('job', j.job, 'role', j.role, 'kind', j.kind, 'count', p.n, 'rupees', p.total, 'people', p.list) order by j.at), '[]')
      from public.ai_jobs() j
      join public.ai_staff x on x.role = j.role and x.school_id = p_school and x.status = 'working'
      cross join lateral (
        select count(*) as n, sum(y.rupees) as total,
          jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', y.id, 'name', y.name, 'sub', y.sub, 'rupees', y.rupees, 'phone', y.phone)) order by y.rupees desc nulls last, y.name) as list
        from public.ai_people(p_school, j.job) y
      ) p
      where s.plan = 'premium' and public.ai_may(p_school, j.job) and p.n > 0
    ),
    'done', (
      select coalesce(jsonb_agg(jsonb_build_object('job', l.job, 'count', l.recipients, 'by', l.approved_name, 'at', l.created_at) order by l.created_at desc), '[]')
      from (
        select * from public.ai_employee_log x
        where x.school_id = p_school and public.ai_may(p_school, x.job)
        order by x.created_at desc limit 5
      ) l
    )
  );
end
$$;

-- Approved: does the job for the chosen people it still applies to. Returns
-- how many, and the message batch for the app to announce.
create function public.ai_staff_run(p_school uuid, p_job text, p_ids text[], p_body text default null) returns jsonb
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
    where s.id = p_school and s.plan = 'premium' and j.job = p_job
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

-- The staff's devices for one approved note, once, while it is new.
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
    ('wishes', 'Happy birthday!', 'Best wishes from everyone at ' || school, false, '/')
  ) w (job, title, words, names, go) on w.job = l.job;
end
$$;

-- What did it all before
drop function public.ai_employee_run(uuid, text, uuid[], text);
drop function public.ai_employee_students(uuid, text);
drop function public.ai_employee_classes(uuid);

do $$
declare f text;
begin
  foreach f in array array['ai_hire(uuid, text, text, int)', 'ai_rename(uuid, text, text)', 'ai_let_go(uuid, text)', 'ai_staff_run(uuid, text, text[], text)',
    'admin_ai_staff()', 'admin_ai_set(uuid, text, boolean)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  foreach f in array array['push_ai_hire()', 'hire_push(uuid)', 'ai_jobs()', 'ai_class_teachers(uuid)', 'ai_found(uuid, text)', 'ai_people(uuid, text)', 'ai_may(uuid, text)', 'role_words(text)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end
$$;
grant execute on function public.hire_push(uuid) to service_role;
