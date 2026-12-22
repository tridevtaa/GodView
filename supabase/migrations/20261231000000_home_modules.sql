-- What the last of Home's cards read: a visitor register, who handed in
-- homework, how much of the syllabus is done, students' achievements, an
-- owner's schools side by side, and a child's bus for their parents.

-- ---------------------------------------------------------- visitors ---
-- The front desk's register. Seen and kept by whoever has Admissions.
create table public.visitors (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 80),
  phone text check (length(phone) <= 20),
  purpose text not null default 'Other' check (length(trim(purpose)) between 1 and 60),
  meeting text check (length(meeting) <= 80), -- who they came to see
  in_at timestamptz not null default now(),
  out_at timestamptz check (out_at is null or out_at >= in_at),
  created_by text not null default public.current_email()
);
create index visitors_by_day on public.visitors (school_id, in_at desc);

alter table public.visitors enable row level security;
revoke all on public.visitors from anon, authenticated;
grant select, insert, delete on public.visitors to authenticated;
grant update (out_at) on public.visitors to authenticated;

create policy "admissions viewers read visitors" on public.visitors
  for select to authenticated using (school_id in (select public.schools_wide('admissions', 1)));
create policy "admissions editors add visitors" on public.visitors
  for insert to authenticated
  with check (school_id in (select public.schools_wide('admissions', 2)) and created_by = public.current_email());
create policy "admissions editors sign visitors out" on public.visitors
  for update to authenticated
  using (school_id in (select public.schools_wide('admissions', 2)))
  with check (school_id in (select public.schools_wide('admissions', 2)));
create policy "admissions editors remove visitors" on public.visitors
  for delete to authenticated using (school_id in (select public.schools_wide('admissions', 2)));

-- ------------------------------------------------- homework handed in ---
-- A row for each student whose homework the teacher has got. No row: not yet.
create table public.homework_handins (
  homework_id uuid not null references public.homework (id) on delete cascade,
  student_id uuid not null,
  school_id uuid not null,
  late boolean not null default false,
  marked_by text not null default public.current_email(),
  marked_at timestamptz not null default now(),
  primary key (homework_id, student_id),
  foreign key (student_id, school_id) references public.students (id, school_id) on delete cascade
);
create index homework_handins_student on public.homework_handins (student_id);

-- Whether this person teaches that homework's class, and the student is one
-- it was given to.
create function public.can_mark_handin(p_homework uuid, p_student uuid, p_school uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.homework h
    join public.student_enrolments e
      on e.session_id = h.session_id and e.class = h.class and (h.section is null or h.section = e.section)
    where h.id = p_homework and h.school_id = p_school and e.student_id = p_student
      and public.can_teach(h.school_id, h.session_id, e.class, e.section)
      and (
        not exists (select 1 from public.homework_students x where x.homework_id = h.id)
        or exists (select 1 from public.homework_students x where x.homework_id = h.id and x.student_id = p_student)
      )
  )
$$;
revoke execute on function public.can_mark_handin(uuid, uuid, uuid) from public, anon;
grant execute on function public.can_mark_handin(uuid, uuid, uuid) to authenticated;

alter table public.homework_handins enable row level security;
revoke all on public.homework_handins from anon, authenticated;
grant select, insert, update, delete on public.homework_handins to authenticated;

-- (homework's own rules decide which homework this person can see)
create policy "readers of the homework see who handed it in" on public.homework_handins
  for select to authenticated using (exists (select 1 from public.homework h where h.id = homework_id));
create policy "teachers mark homework in" on public.homework_handins
  for insert to authenticated
  with check (public.can_mark_handin(homework_id, student_id, school_id) and marked_by = public.current_email());
create policy "teachers change homework marks" on public.homework_handins
  for update to authenticated using (public.can_mark_handin(homework_id, student_id, school_id))
  with check (public.can_mark_handin(homework_id, student_id, school_id) and marked_by = public.current_email());
create policy "teachers unmark homework" on public.homework_handins
  for delete to authenticated using (public.can_mark_handin(homework_id, student_id, school_id));

-- ---------------------------------------------------- syllabus covered ---
alter table public.syllabus add column done_on date;

create function public.set_syllabus_done(p_id uuid, p_done boolean) returns date
language plpgsql security definer set search_path = '' as $$
declare
  v_day date;
begin
  update public.syllabus y set done_on = case when p_done then coalesce(y.done_on, public.ist_today()) end
  where y.id = p_id and public.can_teach(y.school_id, y.session_id, y.class, y.section)
  returning y.done_on into v_day;
  if not found then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return v_day;
end
$$;
revoke execute on function public.set_syllabus_done(uuid, boolean) from public, anon;
grant execute on function public.set_syllabus_done(uuid, boolean) to authenticated;

-- Units posted and done for each class and subject: a teacher's own classes,
-- or every class for those who see results.
create function public.syllabus_progress(p_session uuid)
returns table (class text, section text, subject text, units bigint, done bigint)
language sql stable security definer set search_path = '' as $$
  select y.class, y.section, y.subject, count(*), count(y.done_on)
  from public.syllabus y
  where y.session_id = p_session
    and (public.can_wide(y.school_id, 'results', 1) or public.teaches_class(y.school_id, y.session_id, y.class, y.section))
  group by y.class, y.section, y.subject
$$;
revoke execute on function public.syllabus_progress(uuid) from public, anon;
grant execute on function public.syllabus_progress(uuid) to authenticated;

-- ------------------------------------------------------- achievements ---
-- One student's awards; the school's wins stay on the noticeboard.
create table public.student_achievements (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  student_id uuid not null,
  title text not null check (length(trim(title)) between 1 and 120),
  category text not null default 'other' check (category in ('sports', 'academic', 'cultural', 'environment', 'other')),
  won_on date not null default public.ist_today(),
  created_by text not null default public.current_email(),
  created_at timestamptz not null default now(),
  foreign key (student_id, school_id) references public.students (id, school_id) on delete cascade
);
create index student_achievements_student on public.student_achievements (student_id, won_on desc);
create index student_achievements_school on public.student_achievements (school_id, won_on desc);

-- Student details editors, and the student's own teachers.
create function public.can_award(p_school uuid, p_student uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.can_wide(p_school, 'students', 2)
    or (not public.is_school_admin(p_school) and public.can_see_student(p_student))
$$;
revoke execute on function public.can_award(uuid, uuid) from public, anon;
grant execute on function public.can_award(uuid, uuid) to authenticated;

alter table public.student_achievements enable row level security;
revoke all on public.student_achievements from anon, authenticated;
grant select, insert, delete on public.student_achievements to authenticated;

create policy "staff who see the student read achievements" on public.student_achievements
  for select to authenticated
  using (school_id in (select public.schools_wide('students', 1)) or public.can_see_student(student_id));
create policy "parents read their children's achievements" on public.student_achievements
  for select to authenticated using (public.is_parent_of(student_id));
create policy "teachers and editors add achievements" on public.student_achievements
  for insert to authenticated with check (public.can_award(school_id, student_id) and created_by = public.current_email());
create policy "writers and editors remove achievements" on public.student_achievements
  for delete to authenticated
  using (public.can_wide(school_id, 'students', 2) or (created_by = public.current_email() and public.can_award(school_id, student_id)));

-- --------------------------------------------------- an owner's schools ---
create function public.my_schools_overview()
returns table (school_id uuid, name text, students bigint, marked bigint, present bigint, billed numeric, collected numeric)
language sql stable security definer set search_path = '' as $$
  select s.id, s.name,
         (select count(*) from public.student_enrolments e where e.session_id = c.id and coalesce(e.status, 'active') = 'active'),
         (select count(*) from public.attendance a where a.session_id = c.id and a.day = public.ist_today()),
         (select count(*) from public.attendance a where a.session_id = c.id and a.day = public.ist_today() and a.status in ('present', 'late')),
         coalesce(f.billed, 0), coalesce(f.collected, 0)
  from public.school_members m
  join public.schools s on s.id = m.school_id and s.archived_at is null
  left join lateral (select public.current_session(s.id) as id) c on true
  left join lateral public.fee_session_summary(c.id) f on true
  where m.email = public.current_email() and m.role = 'owner'
  order by s.created_at
$$;
revoke execute on function public.my_schools_overview() from public, anon;
grant execute on function public.my_schools_overview() to authenticated;

-- -------------------------------------------------------- a child's bus ---
-- The route, stop and times. Drivers' phone numbers stay with the school.
create function public.child_bus(p_student uuid)
returns table (uses_bus boolean, route text, stop text, pickup_at time, drop_at time, bus text)
language sql stable security definer set search_path = '' as $$
  select coalesce(v.uses_bus, false), coalesce(r.name, v.transport_route), coalesce(t.name, v.pickup_point),
         coalesce(t.pickup_at, r.morning_at), coalesce(t.drop_at, r.evening_at), b.number
  from public.students s
  left join public.student_private v on v.student_id = s.id
  left join public.bus_stops t on t.id = v.bus_stop_id and t.school_id = s.school_id
  left join public.bus_routes r on r.id = t.route_id and r.school_id = s.school_id
  left join public.buses b on b.id = r.bus_id and b.status = 'active'
  where s.id = p_student and public.is_parent_of(p_student)
$$;
revoke execute on function public.child_bus(uuid) from public, anon;
grant execute on function public.child_bus(uuid) to authenticated;

-- ------------------------------------------------------ the datesheet ---
-- Principals and academic heads see results but couldn't read the exam
-- dates, so Home told them every mark was in.
create policy "results viewers read datesheet" on public.datesheets
  for select to authenticated using (school_id in (select public.schools_wide('results', 1)));
