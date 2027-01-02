-- Automations: owners and admins can let the AI staff do some of their jobs by
-- themselves, at a time they choose. Off until someone turns one on; turning it
-- on is the approval, in the words they saw. Who a job is for, and how long
-- before the same person hears about it again, stay as in ai_found and ai_jobs.

create table public.ai_auto (
  school_id uuid not null references public.schools (id) on delete cascade,
  job text not null,
  is_on boolean not null default true,
  at time not null,
  after int, -- fees: days late; due: days before
  every int, -- fees: days between two reminders
  whatsapp boolean not null default false,
  body text,
  set_by text not null,
  set_name text not null,
  updated_at timestamptz not null default now(),
  ran_on date, -- done with this day
  ran_at timestamptz,
  ran_count int,
  problem text, -- the last try failed: the job waits for a person again
  primary key (school_id, job)
);
alter table public.ai_auto enable row level security;
revoke all on public.ai_auto from anon, authenticated;

alter table public.ai_employee_log add column auto boolean not null default false;

-- The jobs that can. early, late: when it may be set for; days: on school days,
-- Monday to Saturday, or every day; after, every: what there is to choose, the
-- first is how it is without an automation.
create function public.ai_auto_jobs()
returns table (job text, at time, early time, late time, days text, after int[], every int[])
language sql immutable set search_path = '' as $$
  values
    ('fees', time '10:00', time '09:00', time '19:00', 'week', array[15, 1, 3, 7, 30], array[7, 3, 14, 30]),
    ('due', '10:00', '09:00', '19:00', 'week', array[5, 1, 3, 7], null),
    ('absent', '11:00', '09:30', '15:00', 'school', null, null),
    ('birthdays', '08:00', '07:00', '12:00', 'all', null, null),
    ('replies', '10:00', '09:00', '18:00', 'school', null, null),
    ('visitors', '18:00', '16:00', '20:00', 'all', null, null),
    ('exams', '16:00', '09:00', '19:00', 'week', null, null),
    ('low', '16:00', '09:00', '19:00', 'school', null, null),
    ('attendance', '10:00', '09:00', '12:00', 'school', null, null),
    ('homework', '15:00', '13:00', '19:00', 'school', null, null),
    ('marks', '10:00', '09:00', '18:00', 'school', null, null),
    ('checkin', '09:30', '09:00', '12:00', 'school', null, null),
    ('details', '11:00', '09:00', '18:00', 'school', null, null),
    ('wishes', '08:00', '07:00', '12:00', 'all', null, null),
    ('welcome', '16:00', '09:00', '19:00', 'week', null, null),
    ('tests', '10:00', '09:00', '19:00', 'week', null, null),
    ('forms', '11:00', '09:00', '19:00', 'week', null, null),
    ('stops', '12:00', '09:00', '19:00', 'week', null, null),
    ('docs', '12:00', '09:00', '19:00', 'week', null, null)
$$;

-- Goes by itself here, so it isn't waiting for anyone
create function public.ai_is_auto(p_school uuid, p_job text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.ai_auto a
    join public.ai_jobs() j on j.job = a.job
    join public.ai_staff x on x.school_id = a.school_id and x.role = j.role and x.status = 'working'
    join public.schools s on s.id = a.school_id and s.plan = 'premium'
    where a.school_id = p_school and a.job = p_job and a.is_on and a.problem is null
  )
$$;

-- Fees late by more than these days, or due within them
create function public.ai_fees_at(p_school uuid, p_job text, p_days int)
returns table (id text, rupees numeric)
language sql stable security definer set search_path = '' as $$
  select b.student_id::text, sum(b.balance)
  from public.fee_invoice_balances b
  join public.student_enrolments e on e.student_id = b.student_id and e.session_id = public.current_session(p_school) and e.status = 'active'
  where b.school_id = p_school and b.balance > 0.009
    and case when p_job = 'fees' then b.due_date < public.ist_today() - p_days else b.due_date between public.ist_today() and public.ist_today() + p_days end
    and not exists (select 1 from public.upi_claims u where u.student_id = b.student_id and u.status = 'pending')
  group by b.student_id
$$;

-- As before, but fees follow the days chosen while their automation is on
alter function public.ai_found(uuid, text) rename to ai_found_rest;
create function public.ai_found(p_school uuid, p_job text)
returns table (id text, sub text, rupees numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if p_job in ('fees', 'due') then
    return query
    select f.id, null::text, f.rupees
    from public.ai_fees_at(p_school, p_job, coalesce(
      (select a.after from public.ai_auto a where a.school_id = p_school and a.job = p_job and a.is_on), case p_job when 'fees' then 15 else 5 end)) f;
  else
    return query select r.id, r.sub, r.rupees from public.ai_found_rest(p_school, p_job) r;
  end if;
end
$$;

-- As before; what goes by itself is left out, except for the one who does it
-- (ai_auto_run says so), and fees wait the days chosen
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
  where j.job = p_job
    and (current_setting('godview.auto', true) is not distinct from 'on' or not public.ai_is_auto(p_school, p_job))
    and not exists (
      select 1 from public.ai_employee_log l
      where l.school_id = p_school and l.job = p_job and f.id = any (l.people)
        and l.created_at > now() - coalesce(
          -- Two hours short: a reminder at 10:02 counts as the day, not the minute
          (select make_interval(days => x.every) - interval '2 hours' from public.ai_auto x where x.school_id = p_school and x.job = p_job and x.is_on and x.every is not null), j.gap)
    )
$$;

-- What there is to choose from: the jobs of those who work here that this
-- person may approve, how each is set, and who it is about now.
create function public.ai_auto_list(p_school uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  num public.wa_numbers;
  list jsonb;
begin
  if not public.is_school_admin(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select n.* into num from public.wa_numbers n where n.school_id = p_school and n.state = 'on' order by n.created_at limit 1;
  perform set_config('godview.auto', 'on', true);
  select coalesce(jsonb_agg(jsonb_build_object(
    'job', k.job, 'role', j.role, 'kind', j.kind, 'on', coalesce(a.is_on, false), 'days', k.days,
    'at', to_char(coalesce(a.at, k.at), 'HH24:MI'), 'early', to_char(k.early, 'HH24:MI'), 'late', to_char(k.late, 'HH24:MI'),
    'after', coalesce(a.after, k.after[1]), 'afters', (select jsonb_agg(v order by v) from unnest(k.after) v),
    'every', coalesce(a.every, k.every[1]), 'everys', (select jsonb_agg(v order by v) from unnest(k.every) v),
    'whatsapp', coalesce(a.whatsapp, false), 'wa', w.state, 'body', a.body, 'by', a.set_name,
    'ran_at', a.ran_at, 'ran_count', a.ran_count, 'problem', a.is_on and a.problem is not null,
    'now', case when k.after is null then (select jsonb_build_object('count', count(*), 'rupees', 0) from public.ai_people(p_school, k.job)) end,
    'found', (
      select jsonb_object_agg(v, (select jsonb_build_object('count', count(*), 'rupees', coalesce(round(sum(f.rupees)), 0)) from public.ai_fees_at(p_school, k.job, v) f))
      from unnest(k.after) v
    )) order by r.at, j.at), '[]')
  into list
  from public.ai_auto_jobs() k
  join public.ai_jobs() j on j.job = k.job
  join public.ai_roles r on r.role = j.role
  join public.ai_staff x on x.school_id = p_school and x.role = j.role and x.status = 'working'
  join public.schools s on s.id = p_school and s.plan = 'premium'
  left join public.ai_auto a on a.school_id = p_school and a.job = k.job
  left join lateral (
    select z.state from public.wa_templates t join public.wa_template_states z on z.job = t.job and z.version = t.version and z.account = num.account
    where t.job = k.job and z.state in ('approved', 'waiting')
  ) w on true
  where public.ai_may(p_school, k.job)
    and (j.kind <> 'families' or w.state is not null); -- they aren't in the app
  perform set_config('godview.auto', '', true);
  return list;
end
$$;

create function public.ai_auto_set(p_school uuid, p_job text, p_on boolean, p_at text, p_after int default null, p_every int default null, p_whatsapp boolean default false, p_body text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  k record;
  who text := public.current_email();
  nm text;
  words text := nullif(trim(coalesce(p_body, '')), '');
  t time;
begin
  if not public.is_school_admin(p_school) or not public.ai_may(p_school, p_job) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select a.*, j.kind into k from public.ai_auto_jobs() a join public.ai_jobs() j on j.job = a.job where a.job = p_job;
  if k.job is null then
    raise exception 'bad choice';
  end if;
  if not p_on then
    update public.ai_auto set is_on = false, problem = null, updated_at = now() where school_id = p_school and job = p_job;
    return;
  end if;
  if not exists (
    select 1 from public.ai_staff x join public.ai_jobs() j on j.role = x.role join public.schools s on s.id = x.school_id
    where x.school_id = p_school and x.status = 'working' and s.plan = 'premium' and j.job = p_job
  ) then
    raise exception 'not hired';
  end if;
  if p_at is null or p_at !~ '^[0-2][0-9]:[03]0$' then
    raise exception 'bad choice';
  end if;
  t := p_at::time;
  if t not between k.early and k.late
    or coalesce(p_after, 0) <> all (k.after) or coalesce(p_every, 0) <> all (k.every)
    or (k.kind = 'parents' and words is null) or length(words) > 2000 then
    raise exception 'bad choice';
  end if;
  select coalesce(nullif(trim(m.full_name), ''), split_part(m.email, '@', 1)) into nm from public.school_members m where m.school_id = p_school and m.email = who;
  insert into public.ai_auto as a (school_id, job, at, after, every, whatsapp, body, set_by, set_name, ran_on)
  values (p_school, p_job, t, case when k.after is not null then p_after end, case when k.every is not null then p_every end,
    coalesce(p_whatsapp, false) or k.kind = 'families', case when k.kind = 'parents' then words end, who, nm,
    -- Set for a time that has passed: from tomorrow
    case when (now() at time zone 'Asia/Kolkata')::time >= t then public.ist_today() end)
  on conflict (school_id, job) do update set is_on = true, at = excluded.at, after = excluded.after, every = excluded.every, whatsapp = excluded.whatsapp,
    body = excluded.body, set_by = excluded.set_by, set_name = excluded.set_name, ran_on = excluded.ran_on, problem = null, updated_at = now();
end
$$;

-- One of them, now: as the person who turned it on, or the owner once they may
-- no longer. Everything they could and couldn't do holds here too.
create function public.ai_auto_run(p_school uuid, p_job text) returns int
language plpgsql security definer set search_path = '' as $$
declare
  a public.ai_auto;
  k text;
  ids text[];
  r jsonb;
  x record;
  may boolean := false;
begin
  select * into a from public.ai_auto where school_id = p_school and job = p_job;
  select j.kind into k from public.ai_jobs() j where j.job = p_job;
  for x in
    select u.id, m.email from public.school_members m join auth.users u on lower(u.email) = m.email
    where m.school_id = p_school and m.role::text in ('owner', 'admin') and (m.email = a.set_by or m.role::text = 'owner')
    order by m.email = a.set_by desc, m.created_at
  loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub', x.id, 'email', x.email, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    may := public.ai_may(p_school, p_job);
    exit when may;
  end loop;
  if not may then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select array_agg(p.id) into ids from public.ai_people(p_school, p_job) p;
  if ids is null then
    return 0;
  end if;
  -- On WhatsApp once Meta has approved the words; families outside the app wait for that
  if a.whatsapp and exists (
    select 1 from public.wa_numbers n join public.wa_templates t on t.job = p_job
    join public.wa_template_states z on z.account = n.account and z.job = t.job and z.version = t.version and z.state = 'approved'
    where n.school_id = p_school and n.state = 'on'
      and n.id = (select y.id from public.wa_numbers y where y.school_id = p_school and y.state = 'on' order by y.created_at limit 1)
  ) then
    r := public.wa_job(p_school, p_job, ids, a.body);
  elsif k = 'families' then
    return 0;
  else
    r := public.ai_staff_run(p_school, p_job, ids, a.body);
  end if;
  update public.ai_employee_log l set auto = true where l.school_id = p_school and l.job = p_job and l.created_at = now();
  if r ->> 'batch' is not null then
    perform net.http_post(
      url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/push-message',
      headers := public.push_headers(),
      body := jsonb_build_object('batch', r ->> 'batch')
    );
  end if;
  return (r ->> 'count')::int;
end
$$;

-- Every ten minutes: those whose time has come, for two hours. Nobody to write
-- to yet (attendance not marked): looked at again until then.
create function public.ai_auto_tick() returns int
language plpgsql security definer set search_path = '' as $$
declare
  d date := public.ist_today();
  t time := (now() at time zone 'Asia/Kolkata')::time;
  x record;
  n int;
  done int := 0;
  was text := current_setting('request.jwt.claims', true);
begin
  for x in
    select a.school_id, a.job from public.ai_auto a
    join public.ai_auto_jobs() k on k.job = a.job
    join public.ai_jobs() j on j.job = a.job
    join public.ai_staff s on s.school_id = a.school_id and s.role = j.role and s.status = 'working'
    join public.schools c on c.id = a.school_id and c.plan = 'premium'
    where a.is_on and a.ran_on is distinct from d and t >= a.at and t < least(a.at + interval '2 hours', time '21:00')
      and case k.days when 'all' then true when 'week' then extract(isodow from d) <> 7 else public.is_school_day(a.school_id, d) end
    order by a.at, a.school_id, a.job
    for update of a skip locked
  loop
    begin
      perform set_config('godview.auto', 'on', true);
      n := public.ai_auto_run(x.school_id, x.job);
      update public.ai_auto set problem = null, ran_on = case when n > 0 then d else ran_on end,
        ran_at = case when n > 0 then now() else ran_at end, ran_count = case when n > 0 then n else ran_count end
      where school_id = x.school_id and job = x.job;
      done := done + n;
    exception when others then
      update public.ai_auto set problem = left(sqlerrm, 200) where school_id = x.school_id and job = x.job;
    end;
    perform set_config('godview.auto', '', true), set_config('request.jwt.claims', coalesce(was, ''), true);
  end loop;
  return done;
end
$$;
select cron.schedule('ai-automations', '*/10 * * * *', 'select public.ai_auto_tick()');

-- The history says which went by themselves
alter function public.ai_history(uuid, text) rename to ai_history_all;
create function public.ai_history(p_school uuid, p_role text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select h.past || jsonb_build_object('done', (
    select coalesce(jsonb_agg(case when l.auto then x.line || '{"auto": true}' else x.line end order by x.nth), '[]')
    from jsonb_array_elements(h.past -> 'done') with ordinality x (line, nth)
    left join public.ai_employee_log l on l.id = (x.line ->> 'id')::uuid and l.school_id = p_school
  ))
  from (select public.ai_history_all(p_school, p_role) as past) h
$$;

-- The Monday fee note and the 11 am absence note, unless the AI staff write to
-- that family by themselves. Both links end in the child's id.
create or replace function public.daily_push(p_slot text)
returns table (sub_endpoint text, sub_p256dh text, sub_auth text, title text, body text, url text, platform text)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  d date := public.ist_today();
  fresh boolean := false;
begin
  if p_slot <> 'todo' then
    return query
    select x.* from public.daily_push_slots(p_slot) x
    where p_slot not in ('fees', 'absent') or not exists (
      select 1 from public.students s where s.id::text = right(x.url, 36) and public.ai_is_auto(s.school_id, p_slot)
    );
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

revoke all on function public.ai_auto_jobs(), public.ai_is_auto(uuid, text), public.ai_fees_at(uuid, text, int), public.ai_found(uuid, text), public.ai_found_rest(uuid, text), public.ai_people(uuid, text),
  public.ai_auto_run(uuid, text), public.ai_auto_tick(), public.ai_history_all(uuid, text), public.daily_push(text) from public, anon, authenticated;
revoke all on function public.ai_auto_list(uuid), public.ai_auto_set(uuid, text, boolean, text, int, int, boolean, text), public.ai_history(uuid, text) from public, anon;
grant execute on function public.ai_auto_list(uuid), public.ai_auto_set(uuid, text, boolean, text, int, int, boolean, text), public.ai_history(uuid, text) to authenticated;
grant execute on function public.daily_push(text) to service_role;
