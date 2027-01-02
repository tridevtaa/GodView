-- WhatsApp: the school has its own number, and its AI staff write from it.
-- What a parent writes goes to the AI employee it's for, with an answer
-- ready; someone here sends it. Approved reminders can go out there too, in
-- words WhatsApp has approved beforehand (it allows no others to a person
-- who hasn't written in the last 24 hours).
--   Meta's side is the whatsapp function; docs/whatsapp.md has the setup.

-- How each one signs, after their name
alter table public.ai_roles add column desk text not null default 'School office';
update public.ai_roles r set desk = d.desk
from (values ('receptionist', 'Reception'), ('accountant', 'Accounts'), ('hr', 'HR'), ('admissions', 'Admissions'), ('academic', 'Academics'), ('transport', 'Transport'), ('sales', 'Admissions')) d (role, desk)
where d.role = r.role;

create table public.wa_numbers (
  id text primary key check (id ~ '^\d{5,30}$'), -- Meta's id for the number
  school_id uuid not null references public.schools (id) on delete cascade,
  account text not null check (account ~ '^\d{5,30}$'), -- Meta's id for the school's WhatsApp account
  number text not null,
  state text not null default 'new' check (state in ('new', 'on', 'error', 'off')),
  problem text,
  pin text not null default lpad((floor(random() * 1000000))::int::text, 6, '0'), -- registers the number with Meta
  created_by text not null default public.current_email(),
  created_at timestamptz not null default now()
);
create index wa_numbers_school on public.wa_numbers (school_id);

-- The reminders WhatsApp is asked to approve: one for a job, and the brief.
-- {{child}} and {{amount}} are the family's, {{teacher}} and {{what}} of someone
-- who works here, {{school}} and {{name}} (who signs) the school's.
create table public.wa_templates (
  job text primary key,
  version int not null default 1, -- new words need a new version, and approval again
  body text not null
);
insert into public.wa_templates (job, body) values
  ('absent', E'Dear parent, we marked {{child}} absent today at {{school}}. Please reply here with the reason, so we can note it.\n\n{{name}}, Reception'),
  ('fees', E'Dear parent, school fees of ₹{{amount}} are overdue for {{child}} at {{school}}. Please pay in the Godview app or at the school office. If you have already paid, reply here and we will check.\n\n{{name}}, Accounts'),
  ('due', E'Dear parent, school fees of ₹{{amount}} are due in the next few days for {{child}} at {{school}}. You can pay in the Godview app or at the school office.\n\n{{name}}, Accounts'),
  ('exams', E'Dear parent, exams start in the next few days for {{child}} at {{school}}. The dates are in the Godview app. Reply here if you have a question.\n\n{{name}}, Academics'),
  ('low', E'Dear parent, attendance over the last two months is below 75% for {{child}} at {{school}}. The board asks for 75% in the exam classes. Reply here if something is keeping them from school.\n\n{{name}}, Academics'),
  ('stops', E'Dear parent, we have no bus stop noted for {{child}} at {{school}}. Please reply here with the stop you use.\n\n{{name}}, Transport'),
  ('docs', E'Dear parent, a document is missing in our records for {{child}} at {{school}}, such as the birth certificate or Aadhaar card. Please bring a copy to the school office this week.\n\n{{name}}, School office'),
  ('tests', E'Hello from {{school}}. This is a reminder about the admission test for {{child}} in the next two days. Please come 15 minutes early, and reply here if you cannot come.\n\n{{name}}, Admissions'),
  ('forms', E'Hello from {{school}}. To finish the admission of {{child}} we still need some papers, such as the birth certificate or Aadhaar card. Please bring a copy to the school office.\n\n{{name}}, Admissions'),
  ('cover', E'Hello {{teacher}}, please take an extra class today at {{school}}: {{what}}. Reply here if you cannot.\n\n{{name}}, HR'),
  ('checkin', E'Hello {{teacher}}, you have not checked in yet today at {{school}}. Please check in with the Godview app, or reply here if you are away.\n\n{{name}}, HR'),
  ('details', E'Hello {{teacher}}, some of your details are still missing in the records of {{school}}: {{what}}. Please give them to the school office.\n\n{{name}}, HR'),
  ('attendance', E'Hello {{teacher}}, attendance is not marked yet today for {{what}} at {{school}}. Please mark it in the Godview app.\n\n{{name}}, Academics'),
  ('homework', E'Hello {{teacher}}, there is no homework yet today for {{what}} at {{school}}. Please add it in the Godview app.\n\n{{name}}, Academics'),
  ('marks', E'Hello {{teacher}}, exam marks are still to be entered for {{what}} at {{school}}. Please enter them in the Godview app.\n\n{{name}}, Academics'),
  ('replies', E'Hello {{teacher}}, parents at {{school}} are waiting for your reply about {{what}}. Please answer them in the Godview app.\n\n{{name}}, Reception'),
  ('brief', E'Good morning. Your brief for {{school}}: {{brief}}. Open the Godview app to go through it.\n\n{{name}}, AI staff');

create table public.wa_template_states (
  account text not null,
  job text not null references public.wa_templates (job) on delete cascade,
  version int not null,
  state text not null check (state in ('waiting', 'approved', 'refused')),
  problem text,
  at timestamptz not null default now(),
  primary key (account, job, version)
);

-- One person writing with one number. phone is missing for people who hide it
-- behind a WhatsApp username; user_id is what Meta calls them then.
create table public.wa_chats (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  number_id text not null references public.wa_numbers (id) on delete cascade,
  phone text,
  user_id text,
  name text not null default '', -- as they call themselves on WhatsApp
  role text references public.ai_roles (role), -- null: to be sorted
  waiting boolean not null default false, -- for an answer
  told boolean not null default false, -- the office, that they wait
  stopped boolean not null default false, -- asked for no more reminders
  draft text, -- the answer that is ready
  last_in timestamptz, -- free words may be sent for 24 hours after this
  last_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  check (phone is not null or user_id is not null),
  unique (number_id, phone),
  unique (number_id, user_id)
);
create index wa_chats_waiting on public.wa_chats (school_id, last_at desc) where waiting;

create table public.wa_messages (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid not null references public.wa_chats (id) on delete cascade,
  school_id uuid not null references public.schools (id) on delete cascade,
  wamid text unique, -- Meta's id for the message
  out boolean not null,
  role text, -- who signed it
  kind text not null default 'text' check (kind in ('text', 'image', 'document', 'audio', 'video', 'other')),
  body text not null default '',
  file jsonb, -- { name, path }
  job text, -- a reminder: sent as its template, with these words filled in
  version int,
  vars jsonb,
  state text not null check (state in ('in', 'queued', 'sending', 'sent', 'delivered', 'read', 'failed')),
  problem text,
  tries int not null default 0,
  after timestamptz not null default now(), -- not to be sent before
  by_email text,
  by_name text,
  at timestamptz not null default now(),
  moved_at timestamptz not null default now()
);
-- Who gets the morning brief on WhatsApp. They ask for it from their own phone,
-- with a code only they were shown, so it can't go to a mistyped number.
create table public.wa_briefs (
  school_id uuid not null,
  email text not null,
  chat_id uuid references public.wa_chats (id) on delete cascade, -- null until they wrote
  code text,
  asked_at timestamptz not null default now(),
  primary key (school_id, email),
  foreign key (school_id, email) references public.school_members (school_id, email) on update cascade on delete cascade
);
create index wa_briefs_chat on public.wa_briefs (chat_id);

create index wa_messages_chat on public.wa_messages (chat_id, at desc);
create index wa_messages_queue on public.wa_messages (after) where state in ('queued', 'sending');
create index wa_messages_answers on public.wa_messages (school_id, at desc) where out and job is null;

alter table public.wa_numbers enable row level security;
alter table public.wa_templates enable row level security;
alter table public.wa_template_states enable row level security;
alter table public.wa_chats enable row level security;
alter table public.wa_messages enable row level security;
alter table public.wa_briefs enable row level security;
revoke all on public.wa_numbers, public.wa_templates, public.wa_template_states, public.wa_chats, public.wa_messages, public.wa_briefs from anon, authenticated;
grant select, insert, update, delete on public.wa_numbers, public.wa_template_states, public.wa_chats, public.wa_messages to service_role;
grant select on public.wa_templates, public.ai_staff, public.ai_roles to service_role;

insert into storage.buckets (id, name, public, file_size_limit) values ('school-whatsapp', 'school-whatsapp', false, 16777216);

-- ------------------------------------------------------------ who may see ---

-- With the role's own area; admins see what is to be sorted
create function public.may_see_wa(p_school uuid, p_role text) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.runs_school(p_school) and case
    when p_role is null then public.is_school_admin(p_school)
    else public.can_wide(p_school, case p_role
      when 'accountant' then 'fees' when 'hr' then 'staff' when 'admissions' then 'admissions' when 'sales' then 'admissions'
      when 'academic' then 'results' when 'transport' then 'transport' else 'students' end, 1)
  end
$$;

create function public.may_see_wa_file(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.wa_chats c
    where c.school_id::text = split_part(p_name, '/', 1) and c.id::text = split_part(p_name, '/', 2) and public.may_see_wa(c.school_id, c.role)
  )
$$;
create policy "who may read a chat opens its files" on storage.objects for select to authenticated
  using (bucket_id = 'school-whatsapp' and public.may_see_wa_file(name));

-- "Arjun, Accounts"; the school's name when nobody with the role works here
create function public.wa_sign(p_school uuid, p_role text) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select a.name || ', ' || r.desk from public.ai_staff a join public.ai_roles r on r.role = a.role where a.school_id = p_school and a.role = p_role and a.status = 'working'),
    (select s.name from public.schools s where s.id = p_school))
$$;

-- The children of whoever has this number, by class
create function public.wa_children(p_school uuid, p_phone text) returns table (id uuid, name text, class text)
language sql stable security definer set search_path = '' as $$
  select s.id, s.name, public.class_text(e.class, e.section)
  from public.guardians g
  join public.guardian_students x on x.guardian_id = g.id and not x.removed
  join public.students s on s.id = x.student_id
  join public.student_enrolments e on e.student_id = s.id and e.session_id = public.current_session(p_school) and e.status = 'active'
  where g.school_id = p_school and g.phone = p_phone
  order by s.name
$$;

-- A number of someone who works here
create function public.wa_staff_phone(p_school uuid, p_email text) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select c.phone from public.wa_briefs b join public.wa_chats c on c.id = b.chat_id where b.school_id = p_school and b.email = p_email),
    (select public.normalise_phone(m.phone) from public.school_members m where m.school_id = p_school and m.email = p_email),
    (select public.normalise_phone(x.phone) from public.employees x where x.school_id = p_school and lower(x.email) = p_email and x.status = 'active' and public.normalise_phone(x.phone) is not null limit 1))
$$;

-- Who works here with this chat's number
create function public.wa_member(p_chat public.wa_chats) returns table (email text, name text, title text)
language sql stable security definer set search_path = '' as $$
  select m.email, nullif(trim(m.full_name), ''), public.role_words(m.role::text)
  from public.school_members m
  where m.school_id = p_chat.school_id and (
    exists (select 1 from public.wa_briefs b where b.chat_id = p_chat.id and b.email = m.email and b.school_id = m.school_id)
    or public.wa_staff_phone(m.school_id, m.email) = p_chat.phone)
  order by exists (select 1 from public.wa_briefs b where b.chat_id = p_chat.id and b.email = m.email) desc, m.created_at limit 1
$$;

-- What to call them, and who they are to the school
create function public.wa_who(p_chat public.wa_chats) returns table (name text, sub text)
language sql stable security definer set search_path = '' as $$
  select
    coalesce(
      (select m.name from public.wa_member(p_chat) m),
      (select nullif(trim(g.name), '') from public.guardians g where g.school_id = p_chat.school_id and g.phone = p_chat.phone),
      (select nullif(trim(a.parent_name), '') from public.admissions a where a.school_id = p_chat.school_id and public.normalise_phone(a.parent_phone) = p_chat.phone order by a.created_at desc limit 1),
      nullif(trim(p_chat.name), ''), p_chat.phone, 'Someone new'),
    coalesce(
      (select m.title from public.wa_member(p_chat) m),
      (select string_agg(k.name || ', ' || k.class, ' and ' order by k.name) from public.wa_children(p_chat.school_id, p_chat.phone) k),
      (select 'Asked about ' || coalesce(nullif(trim(a.class_wanted), ''), 'admission') from public.admissions a
        where a.school_id = p_chat.school_id and p_chat.phone in (public.normalise_phone(a.parent_phone), public.normalise_phone(a.mother_phone)) order by a.created_at desc limit 1),
      'Not in your records')
$$;

-- ----------------------------------------------------------- for the school ---

-- The number, who waits for an answer, what was answered lately, the words of
-- each reminder that may go out (what is theirs left open), who works here with
-- a phone number, and whether the caller gets the brief (null: nobody can yet)
create function public.wa_box(p_school uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  boss boolean := public.is_school_admin(p_school);
  num public.wa_numbers;
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select n.* into num from public.wa_numbers n join public.schools s on s.id = n.school_id
  where n.school_id = p_school and n.state = 'on' and s.plan = 'premium' order by n.created_at limit 1;
  if num.id is null then
    return jsonb_build_object('chats', '[]'::jsonb, 'done', '[]'::jsonb, 'words', '{}'::jsonb);
  end if;
  return jsonb_build_object(
    'admin', boss,
    'number', num.number,
    'chats', (
      select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'role', c.at_work, 'name', w.name, 'sub', w.sub, 'at', c.last_at, 'ready', c.draft is not null,
        'failed', (select m.out and m.state = 'failed' from public.wa_messages m where m.chat_id = c.id order by m.at desc, m.id desc limit 1),
        'says', (select case when m.body <> '' then left(m.body, 160) else case m.kind when 'image' then 'Photo' when 'audio' then 'Voice message' when 'video' then 'Video' when 'document' then 'Document' else 'Message' end end
          from public.wa_messages m where m.chat_id = c.id and not m.out order by m.at desc, m.id limit 1)) order by c.last_at desc), '[]')
      from (
        select x.*, (select a.role from public.ai_staff a where a.school_id = p_school and a.role = x.role and a.status = 'working') as at_work
        from public.wa_chats x
        where x.school_id = p_school and x.waiting and public.may_see_wa(p_school, x.role)
        order by x.last_at desc limit 100
      ) c
      cross join lateral public.wa_who((select y from public.wa_chats y where y.id = c.id)) w
      where c.at_work is not null or boss
    ),
    'done', (
      select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'role', d.role, 'job', 'chat', 'count', d.people, 'names', d.names, 'by', d.by_name, 'at', d.at) order by d.at desc), '[]')
      from (
        select (array_agg(m.id order by m.at desc))[1] as id, m.role, m.by_name, max(m.at) as at, count(distinct m.chat_id) as people,
          (array_agg(distinct w.name))[1:3] as names
        from public.wa_messages m
        join public.wa_chats c on c.id = m.chat_id
        cross join lateral public.wa_who(c) w
        where m.school_id = p_school and m.out and m.job is null and m.by_email is not null and m.state <> 'failed' and m.at > now() - interval '30 days' and public.may_see_wa(p_school, m.role)
        group by m.role, m.by_name, (m.at at time zone 'Asia/Kolkata')::date
        order by max(m.at) desc limit 60
      ) d
    ),
    'words', (
      select coalesce(jsonb_object_agg(t.job, replace(replace(t.body, '{{school}}', s.name), '{{name}}', a.name)), '{}')
      from public.wa_templates t
      join public.wa_template_states x on x.account = num.account and x.job = t.job and x.version = t.version and x.state = 'approved'
      join public.ai_jobs() j on j.job = t.job
      join public.ai_staff a on a.school_id = p_school and a.role = j.role and a.status = 'working'
      join public.schools s on s.id = p_school
      where public.ai_may(p_school, t.job)
    ),
    'phones', (select coalesce(jsonb_agg(m.email), '[]') from public.school_members m where m.school_id = p_school and public.wa_staff_phone(p_school, m.email) is not null),
    'brief', (
      select jsonb_build_object('on', c.id is not null, 'to', c.phone)
      from public.wa_templates t
      join public.wa_template_states x on x.account = num.account and x.job = t.job and x.version = t.version and x.state = 'approved'
      left join public.wa_briefs b on b.school_id = p_school and b.email = public.current_email()
      left join public.wa_chats c on c.id = b.chat_id and c.number_id = num.id and not c.stopped
      where t.job = 'brief'
    )
  );
end
$$;

-- One chat, opened. until: when free words stop being allowed.
create function public.wa_chat(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  c public.wa_chats;
  w record;
begin
  select * into c from public.wa_chats where id = p_id;
  if c.id is null or not public.may_see_wa(c.school_id, c.role) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into w from public.wa_who(c);
  return jsonb_build_object('id', c.id, 'role', c.role, 'name', w.name, 'sub', w.sub,
    'phone', case when public.can_wide(c.school_id, 'students', 1) then c.phone end,
    'waiting', c.waiting, 'stopped', c.stopped, 'draft', c.draft, 'until', c.last_in + interval '24 hours', 'sign', public.wa_sign(c.school_id, c.role),
    'last', (select m.id from public.wa_messages m where m.chat_id = c.id order by m.at desc, m.id desc limit 1),
    'messages', (
      select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'out', m.out, 'kind', m.kind, 'body', m.body, 'file', m.file, 'state', m.state, 'problem', m.problem, 'by', m.by_name, 'at', m.at) order by m.at, m.id), '[]')
      from (select * from public.wa_messages x where x.chat_id = c.id
        -- A brief has figures in it that whoever answers here may not see
        and (x.job is distinct from 'brief' or exists (select 1 from public.wa_briefs b where b.chat_id = c.id and b.email = public.current_email()))
        order by x.at desc, x.id desc limit 60) m
    ));
end
$$;

-- Sends what is waiting to be sent, now
create function public.wa_go() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/whatsapp', headers := public.push_headers(), body := '{"send": true}'::jsonb);
exception when others then
  null; -- the clock below sends it
end
$$;

create function public.wa_mine(p_id uuid, p_last uuid) returns public.wa_chats
language plpgsql security definer set search_path = '' as $$
declare
  c public.wa_chats;
begin
  select * into c from public.wa_chats where id = p_id for update;
  if c.id is null or not public.may_see_wa(c.school_id, c.role) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  -- They wrote again, or someone else answered, since it was opened
  if p_last is distinct from (select m.id from public.wa_messages m where m.chat_id = p_id order by m.at desc, m.id desc limit 1) then
    raise exception 'something new';
  end if;
  return c;
end
$$;

create function public.wa_reply(p_id uuid, p_last uuid, p_body text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.wa_chats := public.wa_mine(p_id, p_last);
  words text := trim(coalesce(p_body, ''));
begin
  if length(words) not between 1 and 2000 then
    raise exception 'bad message';
  end if;
  if c.last_in is null or c.last_in < now() - interval '24 hours' then
    raise exception 'too late';
  end if;
  if not exists (select 1 from public.wa_numbers n join public.schools s on s.id = n.school_id where n.id = c.number_id and n.state = 'on' and s.plan = 'premium') then
    raise exception 'number off';
  end if;
  insert into public.wa_messages (chat_id, school_id, out, role, body, state, by_email, by_name, at)
  values (c.id, c.school_id, true, c.role, words || E'\n\n' || public.wa_sign(c.school_id, c.role), 'queued', public.current_email(),
    coalesce((select nullif(trim(m.full_name), '') from public.school_members m where m.school_id = c.school_id and m.email = public.current_email()), 'the office'), clock_timestamp());
  update public.wa_chats set waiting = false, draft = null, last_at = now() where id = c.id;
  perform public.wa_go();
end
$$;

-- Nothing to answer
create function public.wa_done(p_id uuid, p_last uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.wa_chats := public.wa_mine(p_id, p_last);
begin
  update public.wa_chats set waiting = false, draft = null where id = c.id;
end
$$;

-- To someone else who works here; their own answer is written for it
create function public.wa_move(p_id uuid, p_role text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.wa_chats;
begin
  select * into c from public.wa_chats where id = p_id for update;
  if c.id is null or not public.is_school_admin(c.school_id) or not public.may_see_wa(c.school_id, c.role) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.ai_staff a where a.school_id = c.school_id and a.role = p_role and a.status = 'working') then
    raise exception 'bad choice';
  end if;
  if c.role is distinct from p_role then
    update public.wa_chats set role = p_role, draft = null where id = c.id;
    begin
      perform net.http_post(url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/whatsapp', headers := public.push_headers(), body := jsonb_build_object('draft', c.id));
    exception when others then
      null; -- they write it themselves
    end;
  end if;
end
$$;

-- The school's number, if the words for this job may go out from it
create function public.wa_ready(p_school uuid, p_job text) returns public.wa_numbers
language plpgsql stable security definer set search_path = '' as $$
declare
  num public.wa_numbers;
begin
  select n.* into num from public.wa_numbers n join public.schools s on s.id = n.school_id
  where n.school_id = p_school and n.state = 'on' and s.plan = 'premium' order by n.created_at limit 1;
  if num.id is null or not exists (
    select 1 from public.wa_templates t join public.wa_template_states x on x.job = t.job and x.version = t.version and x.account = num.account and x.state = 'approved' where t.job = p_job
  ) then
    raise exception 'number off';
  end if;
  return num;
end
$$;

create function public.wa_open(p_num public.wa_numbers, p_phone text) returns uuid
language sql security definer set search_path = '' as $$
  insert into public.wa_chats (school_id, number_id, phone) values (p_num.school_id, p_num.id, p_phone)
  on conflict (number_id, phone) do update set last_at = now() returning id
$$;

-- One reminder in its approved words; false for those who asked for no more.
-- p_by: who approved it, nobody for the brief they asked for themselves.
create function public.wa_remind(p_chat uuid, p_role text, p_job text, p_vars jsonb, p_by text default null) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  c public.wa_chats;
  t public.wa_templates;
  v jsonb;
  words text;
  x record;
begin
  select * into c from public.wa_chats where id = p_chat for update;
  if c.stopped then
    return false;
  end if;
  update public.wa_chats set last_at = now(), role = case when waiting then role else p_role end where id = c.id;
  select * into t from public.wa_templates where job = p_job;
  select jsonb_strip_nulls(p_vars) || jsonb_build_object('school', s.name, 'name', a.name) into v
  from public.schools s join public.ai_staff a on a.school_id = s.id and a.role = p_role and a.status = 'working' where s.id = c.school_id;
  words := t.body;
  for x in select * from jsonb_each_text(v) loop
    words := replace(words, '{{' || x.key || '}}', x.value);
  end loop;
  insert into public.wa_messages (chat_id, school_id, out, role, body, job, version, vars, state, by_email, by_name)
  values (c.id, c.school_id, true, p_role, words, t.job, t.version, v, 'queued', p_by,
    case when p_by is not null then coalesce((select nullif(trim(m.full_name), '') from public.school_members m where m.school_id = c.school_id and m.email = p_by), 'the office') end);
  return true;
end
$$;

-- People who work here, one message each: [{ email, what }]. How many went.
create function public.wa_tell(p_num public.wa_numbers, p_job text, p_list jsonb) returns int
language plpgsql security definer set search_path = '' as $$
declare
  r record;
  n int := 0;
begin
  for r in
    select distinct on (y.phone) y.phone, y.what, y.role, coalesce(nullif(split_part(trim(m.full_name), ' ', 1), ''), 'there') as teacher
    from (select x ->> 'email' as email, left(x ->> 'what', 300) as what, public.wa_staff_phone(p_num.school_id, x ->> 'email') as phone, j.role
      from jsonb_array_elements(p_list) x join public.ai_jobs() j on j.job = p_job) y
    join public.school_members m on m.school_id = p_num.school_id and m.email = y.email
    where y.phone is not null order by y.phone, m.created_at
  loop
    if public.wa_remind(public.wa_open(p_num, r.phone), r.role, p_job,
      jsonb_build_object('teacher', r.teacher, 'what', case when p_job <> 'checkin' then r.what end), public.current_email()) then
      n := n + 1;
    end if;
  end loop;
  perform public.wa_go();
  return n;
end
$$;

-- An approved reminder, on WhatsApp too: one message for a family, whatever
-- number of children it's about. Same rules and the same history as in the app.
create function public.wa_job(p_school uuid, p_job text, p_ids text[], p_body text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  num public.wa_numbers;
  k text;
  ro text;
  r record;
  sent int := 0;
  got jsonb;
  todo jsonb;
begin
  if not public.runs_school(p_school) or not public.ai_may(p_school, p_job) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  num := public.wa_ready(p_school, p_job);
  select j.kind, j.role into k, ro from public.ai_jobs() j where j.job = p_job;
  if k not in ('parents', 'families', 'staff') then
    raise exception 'bad choice';
  end if;

  -- The same lock as ai_staff_run: two people approving at once reach nobody twice
  perform pg_advisory_xact_lock(hashtext('ai_employee:' || p_school || p_job));
  select jsonb_agg(jsonb_build_object('email', y.id, 'what', y.sub, 'name', y.name, 'rupees', y.rupees, 'phone', coalesce(public.normalise_phone(y.phone),
    case when k = 'parents' then (
      select coalesce(public.normalise_phone(p.parent_phone), public.normalise_phone(p.father_phone), public.normalise_phone(p.mother_phone)) from public.student_private p where p.student_id = y.id::uuid
    ) end))) into todo
  from public.ai_people(p_school, p_job) y where y.id = any (p_ids);
  got := public.ai_staff_run(p_school, p_job, p_ids, p_body);
  if k = 'staff' then
    return got || jsonb_build_object('sent', public.wa_tell(num, p_job, todo));
  end if;

  for r in
    select x ->> 'phone' as phone, regexp_replace(string_agg(distinct x ->> 'name', ', '), ', ([^,]*)$', ' and \1') as child, sum((x ->> 'rupees')::numeric) as rupees
    from jsonb_array_elements(todo) x where x ->> 'phone' is not null group by 1
  loop
    if public.wa_remind(public.wa_open(num, r.phone), ro, p_job, jsonb_build_object('child', r.child, 'amount', to_char(r.rupees, 'FM99,99,99,990')), public.current_email()) then
      sent := sent + 1;
    end if;
  end loop;
  perform public.wa_go();
  return got || jsonb_build_object('sent', sent);
end
$$;

-- Extra classes, told on WhatsApp too
create function public.wa_cover(p_school uuid, p_covers jsonb) returns int
language plpgsql security definer set search_path = '' as $$
declare
  n int := public.ai_cover_set(p_school, p_covers); -- who may, and that they are free
begin
  return public.wa_tell(public.wa_ready(p_school, 'cover'), 'cover',
    (select l.classes from public.ai_employee_log l where l.school_id = p_school and l.job = 'cover' and l.created_at = now() and l.approved_by = public.current_email() order by l.id limit 1));
end
$$;

-- -------------------------------------------------------- the morning brief ---

-- One line from the AI staff for someone who runs the school, with only what
-- they may see; null when there is nothing. owner_brief was this, for the owner.
create function public.brief_for(p_school uuid, p_email text) returns text
language sql stable security definer set search_path = '' as $$
  with here as (
    select a.role from public.ai_staff a join public.schools s on s.id = a.school_id
    where a.school_id = p_school and a.status = 'working' and s.plan = 'premium'
  ),
  -- As access_level, for someone who isn't asking
  me as (
    select m.role::text as role, x.area, case when m.role = 'owner' then 2 else coalesce(mp.level, rp.level, public.default_level(m.role::text, x.area)) end as level
    from public.school_members m cross join (select distinct j.area from public.ai_jobs() j) x
    left join public.member_permissions mp on mp.school_id = m.school_id and mp.email = m.email and mp.area = x.area
    left join public.role_permissions rp on rp.school_id = m.school_id and rp.role = m.role and rp.area = x.area
    where m.school_id = p_school and m.email = p_email and m.role::text in ('owner', 'admin', 'principal')
  ),
  paid as (
    select round(sum(p.amount)) as n from public.fee_payments p
    where p.school_id = p_school and p.status = 'success' and p.paid_on = public.ist_today() - 1 and exists (select 1 from here where role = 'accountant')
      and exists (select 1 from me where area = 'fees' and level > 0)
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
      select count(*) as n from public.ai_jobs() j join here h on h.role = j.role
      join me on me.area = j.area and me.level >= j.level and (me.role <> 'principal' or j.lead)
      cross join lateral public.ai_people(p_school, j.job) p
      where j.job = any (w.jobs)
    ) c where c.n > 0
  )
  select string_agg(y.line, ' · ' order by y.at) from (select * from parts order by at limit 3) y
$$;
create or replace function public.owner_brief(p_school uuid) returns text
language sql stable security definer set search_path = '' as $$
  select public.brief_for(p_school, (select m.email from public.school_members m where m.school_id = p_school and m.role::text = 'owner' order by m.created_at, m.email limit 1))
$$;

-- What to send from their own phone to get it: good for an hour, once
create function public.wa_brief_ask(p_school uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  num public.wa_numbers;
  word text;
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  num := public.wa_ready(p_school, 'brief');
  select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + get_byte(b.x, i) % 31, 1), '') into word
  from (select extensions.gen_random_bytes(8) as x) b, generate_series(0, 7) i;
  insert into public.wa_briefs (school_id, email, code) values (p_school, public.current_email(), word)
  on conflict (school_id, email) do update set code = excluded.code, asked_at = now();
  return jsonb_build_object('number', num.number, 'say', 'Send me the morning brief ' || word);
end
$$;

create function public.wa_brief_off(p_school uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.wa_briefs where school_id = p_school and email = public.current_email()
$$;

-- Who signs the brief: reception, or whoever is first
create function public.wa_first(p_school uuid) returns text
language sql stable security definer set search_path = '' as $$
  select a.role from public.ai_staff a join public.ai_roles r on r.role = a.role where a.school_id = p_school and a.status = 'working' order by r.at limit 1
$$;

-- 8 am on school days, to those who asked; once a day
create function public.wa_brief() returns int
language plpgsql security definer set search_path = '' as $$
declare
  r record;
  n int := 0;
begin
  insert into public.push_runs (slot, day) values ('wa-brief', public.ist_today()) on conflict do nothing;
  if not found then
    return 0;
  end if;
  for r in
    select distinct on (c.id) c.id, public.brief_for(b.school_id, b.email) as line, public.wa_first(b.school_id) as role
    from public.wa_briefs b
    join public.wa_chats c on c.id = b.chat_id and not c.stopped
    join public.wa_numbers n on n.id = c.number_id and n.state = 'on'
    join public.schools s on s.id = b.school_id and s.plan = 'premium'
    join public.wa_templates t on t.job = 'brief'
    join public.wa_template_states x on x.account = n.account and x.job = t.job and x.version = t.version and x.state = 'approved'
    where public.is_school_day(b.school_id, public.ist_today())
    order by c.id, b.asked_at
  loop
    if r.line is not null and r.role is not null and public.wa_remind(r.id, r.role, 'brief', jsonb_build_object('brief', r.line)) then
      n := n + 1;
    end if;
  end loop;
  if n > 0 then
    perform public.wa_go();
  end if;
  return n;
end
$$;

-- ------------------------------------------------------------- for Godview ---

create function public.admin_wa() returns table (id text, school_id uuid, account text, number text, state text, problem text, approved bigint, templates bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  return query
  select n.id, n.school_id, n.account, n.number, n.state, n.problem,
    (select count(*) from public.wa_templates t join public.wa_template_states x on x.job = t.job and x.version = t.version where x.account = n.account and x.state = 'approved'),
    (select count(*) from public.wa_templates)
  from public.wa_numbers n where n.state <> 'off' order by n.created_at;
end
$$;

-- Connects a number (or tries again), or turns it off
create function public.admin_wa_set(p_school uuid, p_id text, p_account text, p_number text, p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  n text;
begin
  perform public.godview_admin_check();
  if not p_on then
    update public.wa_numbers set state = 'off' where id = p_id and school_id = p_school;
    return;
  end if;
  insert into public.wa_numbers (id, school_id, account, number) values (p_id, p_school, p_account, coalesce(public.normalise_phone(p_number), trim(p_number)))
  on conflict (id) do update set account = excluded.account, number = excluded.number, state = 'new', problem = null
    where public.wa_numbers.school_id = p_school
  returning id into n;
  if n is null then
    raise exception 'That number belongs to another school';
  end if;
  perform net.http_post(url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/whatsapp', headers := public.push_headers(), body := jsonb_build_object('connect', n));
end
$$;

-- -------------------------------------------------- for the whatsapp function ---

-- A message that came in. p_waits: it wants an answer ("ok, thank you" doesn't).
-- Nothing back when it isn't for a number of ours, or came before.
create function public.wa_in(p_number text, p_phone text, p_user text, p_name text, p_wamid text, p_kind text, p_body text, p_at timestamptz, p_waits boolean, p_stop boolean default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  num public.wa_numbers;
  c public.wa_chats;
  m uuid;
  asked public.wa_briefs;
begin
  select n.* into num from public.wa_numbers n join public.schools s on s.id = n.school_id where n.id = p_number and n.state = 'on' and s.plan = 'premium';
  if num.id is null or (p_phone is null and p_user is null) or exists (select 1 from public.wa_messages x where x.wamid = p_wamid) then
    return null;
  end if;
  -- Messages from one person come one after the other
  perform pg_advisory_xact_lock(hashtext('wa:' || p_number || coalesce(p_phone, p_user)));
  -- By their number first: what we sent is kept under it
  select * into c from public.wa_chats x where x.number_id = num.id and (x.phone = p_phone or x.user_id = p_user) order by x.phone = p_phone desc nulls last limit 1 for update;
  if c.id is null then
    insert into public.wa_chats (school_id, number_id, phone, user_id) values (num.school_id, num.id, p_phone, p_user) returning * into c;
  end if;
  insert into public.wa_messages (chat_id, school_id, wamid, out, kind, body, state, at) values (c.id, c.school_id, p_wamid, false, p_kind, left(p_body, 4096), 'in',
    -- Always after what was there, however late it comes: whoever has the chat open is told
    greatest(least(p_at, clock_timestamp()), (select max(x.at) + interval '1 millisecond' from public.wa_messages x where x.chat_id = c.id)))
  on conflict (wamid) do nothing returning id into m;
  if m is null then
    return null;
  end if;
  update public.wa_chats x set
    name = coalesce(nullif(left(p_name, 80), ''), x.name),
    phone = coalesce(x.phone, case when not exists (select 1 from public.wa_chats y where y.number_id = num.id and y.phone = p_phone) then p_phone end),
    user_id = case when p_user is null or exists (select 1 from public.wa_chats y where y.number_id = num.id and y.user_id = p_user and y.id <> x.id) then x.user_id else p_user end,
    last_in = greatest(x.last_in, least(p_at, now())), last_at = now(), waiting = x.waiting or p_waits, told = x.told and x.waiting, stopped = coalesce(p_stop, x.stopped),
    draft = case when p_waits then null else x.draft end
  where x.id = c.id;
  -- Someone who runs the school asks for the morning brief, with the code they were shown
  update public.wa_briefs b set chat_id = c.id, code = null
  where b.school_id = c.school_id and b.asked_at > now() - interval '1 hour' and b.code = upper(substring(p_body from '(?i)\mbrief ([a-z0-9]{8})\M'))
  returning * into asked;
  if asked.email is not null then
    update public.wa_chats x set stopped = false, waiting = c.waiting where x.id = c.id;
    insert into public.wa_messages (chat_id, school_id, out, role, body, state, at)
    values (c.id, c.school_id, true, public.wa_first(c.school_id), E'Done. Your brief comes here at 8 in the morning on school days. Reply STOP to end it.\n\n' || public.wa_sign(c.school_id, public.wa_first(c.school_id)), 'queued',
      (select max(x.at) + interval '1 millisecond' from public.wa_messages x where x.chat_id = c.id));
    perform public.wa_go();
    return jsonb_build_object('chat', c.id, 'message', m, 'school', c.school_id, 'waits', false);
  end if;
  if p_stop then
    update public.wa_messages set state = 'failed', problem = 'They asked for no more reminders', moved_at = now() where chat_id = c.id and state = 'queued' and job is not null;
  end if;
  return jsonb_build_object('chat', c.id, 'message', m, 'school', c.school_id, 'waits', c.waiting or p_waits);
end
$$;

-- What an answer may be written from, by role: the school's own notices, and
-- only this person's children. Fees for the Accountant alone.
create function public.wa_facts(p_chat uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  c public.wa_chats;
  s public.schools;
  d date := public.ist_today();
  ses uuid;
  kids jsonb;
begin
  select * into c from public.wa_chats where id = p_chat;
  select * into s from public.schools where id = c.school_id;
  ses := public.current_session(c.school_id);
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('name', k.name, 'class', k.class,
    'attendance_this_month', case when c.role in ('receptionist', 'academic') then (
      select jsonb_build_object('days_marked', count(*), 'absent_on', coalesce(jsonb_agg(a.day order by a.day) filter (where a.status = 'absent'), '[]'), 'today', max(a.status) filter (where a.day = d))
      from public.attendance a where a.student_id = k.id and a.day >= date_trunc('month', d)) end,
    'exams', case when c.role in ('receptionist', 'academic') then (
      select jsonb_agg(jsonb_build_object('exam', x.exam_name, 'subject', x.subject, 'on', x.exam_date, 'at', x.start_time) order by x.exam_date)
      from (select z.* from public.datesheets z join public.student_enrolments e on e.student_id = k.id and e.session_id = ses
        where z.school_id = c.school_id and z.session_id = ses and z.class = e.class and (z.section is null or z.section = e.section) and z.exam_date >= d order by z.exam_date limit 10) x) end,
    'fees', case when c.role = 'accountant' then jsonb_build_object(
      'unpaid', (select coalesce(jsonb_agg(jsonb_build_object('fee', b.label, 'rupees', round(b.balance), 'due', b.due_date) order by b.due_date), '[]')
        from (select * from public.fee_invoice_balances q where q.student_id = k.id and q.balance > 0.009 order by q.due_date limit 8) b),
      'last_payments', (select coalesce(jsonb_agg(jsonb_build_object('rupees', round(p.amount), 'on', p.paid_on, 'receipt', p.receipt_no) order by p.paid_on desc), '[]')
        from (select * from public.fee_payments q where q.student_id = k.id and q.status = 'success' order by q.paid_on desc limit 3) p),
      'being_checked', (select coalesce(jsonb_agg(jsonb_build_object('rupees', round(u.amount), 'on', u.paid_on)), '[]') from public.upi_claims u where u.student_id = k.id and u.status = 'pending')) end,
    'bus', case when c.role in ('transport', 'receptionist') then (
      select case when p.uses_bus then jsonb_build_object('stop', coalesce(b.name, 'none noted'), 'picks_up', b.pickup_at, 'drops', b.drop_at) end
      from public.student_private p left join public.bus_stops b on b.id = p.bus_stop_id where p.student_id = k.id) end))) into kids
  from public.wa_children(c.school_id, c.phone) k;
  return jsonb_strip_nulls(jsonb_build_object(
    'today', d,
    'school', jsonb_build_object('name', s.name, 'phone', s.phone, 'email', s.email, 'office_hours', s.office_hours, 'address', concat_ws(', ', nullif(s.address, ''), nullif(s.city, ''))),
    'they_work_here_as', (select w.title from public.wa_member(c) w),
    'their_extra_classes_today', (select jsonb_agg(jsonb_build_object('class', public.class_text(v.class, v.section), 'period', v.period_no, 'subject', v.subject) order by v.period_no)
      from public.class_covers v join public.wa_member(c) w on w.email = v.email where v.school_id = c.school_id and v.day = d),
    'their_children', kids,
    'their_enquiry', case when c.role in ('admissions', 'sales', 'receptionist') then (
      select jsonb_build_object('child', a.name, 'class', a.class_wanted, 'stage', a.stage, 'test_on', a.test_on) from public.admissions a
      where a.school_id = c.school_id and a.stage in ('enquiry', 'registered') and c.phone in (public.normalise_phone(a.parent_phone), public.normalise_phone(a.mother_phone)) order by a.created_at desc limit 1) end,
    'notices', (select jsonb_agg(jsonb_build_object('title', n.title, 'says', left(n.body, 200), 'for_day', n.event_on)) from (
      select * from public.notices q where q.school_id = c.school_id and q.for_parents order by q.created_at desc limit 4) n),
    'calendar', (select jsonb_agg(jsonb_build_object('what', v.title, 'kind', v.kind, 'from', v.starts_on, 'to', v.ends_on) order by v.starts_on) from (
      select * from public.calendar_events q where q.school_id = c.school_id and q.for_parents and coalesce(q.ends_on, q.starts_on) >= d order by q.starts_on limit 8) v)
  ));
end
$$;

-- What to send next, answers before reminders; each is taken once
create function public.wa_take(p_many int) returns table (id uuid, number_id text, phone text, user_id text, body text, job text, version int, vars jsonb, tries int)
language sql security definer set search_path = '' as $$
  with t as (
    select m.id from public.wa_messages m join public.wa_chats c on c.id = m.chat_id join public.wa_numbers n on n.id = c.number_id and n.state = 'on'
    where m.state = 'queued' and m.after <= now()
    order by m.job is not null, m.at limit p_many
    for update of m skip locked
  ), u as (
    update public.wa_messages m set state = 'sending', tries = m.tries + 1, moved_at = now() from t where m.id = t.id returning m.*
  )
  select u.id, c.number_id, c.phone, c.user_id, u.body, u.job, u.version, u.vars, u.tries from u join public.wa_chats c on c.id = u.chat_id
$$;

-- What became of a message: by our id when it's sent, by Meta's afterwards.
-- It never goes backwards. An answer that didn't arrive is waiting again.
create function public.wa_status(p_id uuid, p_wamid text, p_state text, p_problem text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  steps text[] := array['queued', 'sending', 'sent', 'delivered', 'read'];
  m public.wa_messages;
begin
  update public.wa_messages x set state = p_state, problem = p_problem, wamid = coalesce(x.wamid, p_wamid), moved_at = now()
  where (x.id = p_id or (p_id is null and x.wamid = p_wamid)) and x.out and array_position(steps, x.state) < coalesce(array_position(steps, p_state), 4)
  returning * into m;
  if m.state = 'failed' and m.job is null then
    update public.wa_chats set waiting = true where id = m.chat_id;
  end if;
end
$$;

-- An answer that is ready, unless they wrote again or someone dealt with it
create function public.wa_draft(p_chat uuid, p_message uuid, p_draft text) returns void
language sql security definer set search_path = '' as $$
  update public.wa_chats c set draft = p_draft
  where c.id = p_chat and c.waiting and p_message = (select m.id from public.wa_messages m where m.chat_id = p_chat order by m.at desc, m.id desc limit 1)
$$;

-- Told once when someone starts waiting: the owner and the admins, without
-- what was written
create function public.wa_push(p_chat uuid) returns table (sub_endpoint text, sub_p256dh text, sub_auth text, title text, body text, url text, platform text)
language plpgsql security definer set search_path = '' as $$
declare
  c public.wa_chats;
begin
  update public.wa_chats x set told = true where x.id = p_chat and x.waiting and not x.told returning * into c;
  if c.id is null then
    return;
  end if;
  return query
  select d.endpoint, d.p256dh, d.auth, 'New WhatsApp message'::text, 'For ' || public.wa_sign(c.school_id, c.role), '/?go=ai-employee'::text, d.platform
  from public.school_members m join public.staff_devices() d on d.email = lower(m.email)
  where m.school_id = c.school_id and m.role::text in ('owner', 'admin');
end
$$;

-- Every five minutes: what is still to be sent, and what nobody knows the end
-- of (never sent twice)
create function public.wa_tick() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.wa_status(m.id, null, 'failed', case m.state when 'sending' then 'We couldn’t tell if this was sent' else 'It couldn’t be sent in time' end)
  from public.wa_messages m
  where (m.state = 'sending' and m.moved_at < now() - interval '10 minutes') or (m.state = 'queued' and m.at < now() - interval '12 hours');
  if exists (select 1 from public.wa_messages where state = 'queued' and after <= now()) then
    perform public.wa_go();
  end if;
end
$$;

do $$
declare f text;
begin
  foreach f in array array['wa_box(uuid)', 'wa_chat(uuid)', 'wa_reply(uuid, uuid, text)', 'wa_done(uuid, uuid)', 'wa_move(uuid, text)', 'wa_job(uuid, text, text[], text)', 'wa_cover(uuid, jsonb)', 'wa_brief_ask(uuid)', 'wa_brief_off(uuid)', 'may_see_wa_file(text)',
    'admin_wa()', 'admin_wa_set(uuid, text, text, text, boolean)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  foreach f in array array['may_see_wa(uuid, text)', 'wa_sign(uuid, text)', 'wa_children(uuid, text)', 'wa_who(public.wa_chats)', 'wa_go()', 'wa_mine(uuid, uuid)', 'wa_tick()',
    'wa_staff_phone(uuid, text)', 'wa_member(public.wa_chats)', 'wa_ready(uuid, text)', 'wa_open(public.wa_numbers, text)', 'wa_remind(uuid, text, text, jsonb, text)', 'wa_tell(public.wa_numbers, text, jsonb)',
    'brief_for(uuid, text)', 'wa_first(uuid)', 'wa_brief()'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['wa_in(text, text, text, text, text, text, text, timestamptz, boolean, boolean)', 'wa_facts(uuid)', 'wa_draft(uuid, uuid, text)', 'wa_take(int)', 'wa_status(uuid, text, text, text)', 'wa_push(uuid)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end
$$;

select cron.schedule('whatsapp-tick', '*/5 * * * *', 'select public.wa_tick()');
-- 8 am in India
select cron.schedule('whatsapp-brief', '30 2 * * *', 'select public.wa_brief()');
-- 4:15 am in India: chats quiet for a year go, with their files
select cron.schedule('whatsapp-clean', '45 22 * * *', $$
  select net.http_post(url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/whatsapp', headers := public.push_headers(), body := '{"clean": true}'::jsonb)
$$);
