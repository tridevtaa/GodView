-- School email: a school forwards what it likes to its own Godview address,
-- and each email waits on the page of the AI employee it's for (the
-- Accountant or the Admin head), or to be sorted. People read it and act.
--   Written only by the mail-in function; read through the functions below.

create table public.school_inboxes (
  school_id uuid primary key references public.schools (id) on delete cascade,
  address text not null unique, -- the part before @godview.in
  code text, -- what Gmail sent to prove the address, for a day
  code_for text,
  code_at timestamptz,
  created_by text not null default public.current_email(),
  created_at timestamptz not null default now()
);

create table public.school_mail (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  message_id text not null,
  role text references public.ai_roles (role), -- null: to be sorted
  kind text not null default 'other' check (kind in ('notice', 'statement', 'accounts', 'junk', 'other')),
  from_name text not null default '',
  from_email text not null,
  confirmed boolean not null default false, -- the sender is who it says
  subject text not null default '',
  title text not null,
  todo text not null default '',
  due date,
  body text not null default '',
  files jsonb not null default '[]', -- [{ name, path }]
  state text not null default 'new' check (state in ('new', 'done')),
  sorted boolean not null default false, -- by a person: the AI leaves it alone
  done_by text,
  done_name text,
  at timestamptz not null default now(),
  moved_at timestamptz not null default now(),
  unique (school_id, message_id)
);
create index school_mail_by_state on public.school_mail (school_id, state, at desc);

alter table public.school_inboxes enable row level security;
alter table public.school_mail enable row level security;
revoke all on public.school_inboxes, public.school_mail from anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit) values ('school-mail', 'school-mail', false, 15728640);

-- Whose email someone may read: with the role's own area; admins sort the rest
create function public.may_see_mail(p_school uuid, p_role text) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.runs_school(p_school) and case
    when p_role = 'accountant' then public.can_wide(p_school, 'fees', 1)
    when p_role is not null then public.can_wide(p_school, 'students', 1)
    else public.is_school_admin(p_school)
  end
$$;

create function public.may_see_mail_file(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.school_mail m
    where m.id::text = split_part(p_name, '/', 2) and m.school_id::text = split_part(p_name, '/', 1) and public.may_see_mail(m.school_id, m.role)
  )
$$;
create policy "who may read an email opens its files" on storage.objects for select to authenticated
  using (bucket_id = 'school-mail' and public.may_see_mail_file(name));

-- What waits, for whom, and what was dealt with lately. role is null where
-- nobody with that role works here, so someone sorts it.
create function public.ai_mail(p_school uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  boss boolean := public.is_school_admin(p_school);
  b public.school_inboxes;
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.schools s where s.id = p_school and s.plan = 'premium') then
    return jsonb_build_object('mails', '[]'::jsonb, 'done', '[]'::jsonb);
  end if;
  if boss then
    select * into b from public.school_inboxes where school_id = p_school;
  end if;
  return jsonb_build_object(
    'admin', boss,
    'address', b.address || '@godview.in',
    'code', case when b.code_at > now() - interval '1 day' then b.code end,
    'code_for', b.code_for,
    'ready', b.code_at is not null or exists (select 1 from public.school_mail x where x.school_id = p_school and x.at > b.created_at),
    'mails', (
      select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'role', m.at_work, 'kind', m.kind, 'from', coalesce(nullif(m.from_name, ''), m.from_email), 'email', m.from_email,
        'confirmed', m.confirmed, 'title', m.title, 'todo', m.todo, 'due', m.due, 'files', jsonb_array_length(m.files), 'at', m.at) order by m.kind = 'junk', m.at desc), '[]')
      from (
        select x.*, (select a.role from public.ai_staff a where a.school_id = p_school and a.role = x.role and a.status = 'working') as at_work
        from public.school_mail x
        where x.school_id = p_school and x.state = 'new' and public.may_see_mail(p_school, x.role)
        order by x.kind = 'junk', x.at desc limit 100
      ) m where m.at_work is not null or boss
    ),
    'done', (
      select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'role', m.role, 'job', m.kind, 'title', m.title, 'by', m.done_name, 'at', m.moved_at) order by m.moved_at desc), '[]')
      from (
        select * from public.school_mail x
        where x.school_id = p_school and x.state = 'done' and x.role is not null and x.moved_at > now() - interval '60 days' and public.may_see_mail(p_school, x.role)
        order by x.moved_at desc limit 50
      ) m
    )
  );
end
$$;

create function public.ai_mail_read(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  m public.school_mail;
begin
  select * into m from public.school_mail where id = p_id;
  if m.id is null or not public.may_see_mail(m.school_id, m.role) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return jsonb_build_object('subject', m.subject, 'body', m.body, 'files', m.files);
end
$$;

-- p_to: done, or (admins) office, accountant, sort or junk
create function public.ai_mail_move(p_id uuid, p_to text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  m public.school_mail;
begin
  select * into m from public.school_mail where id = p_id for update;
  if m.id is null or not public.may_see_mail(m.school_id, m.role) or (p_to <> 'done' and not public.is_school_admin(m.school_id)) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if m.state <> 'new' then
    raise exception 'done already';
  end if;
  if p_to = 'done' then
    update public.school_mail set state = 'done', sorted = true, moved_at = now(), done_by = public.current_email(),
      done_name = coalesce((select nullif(trim(x.full_name), '') from public.school_members x where x.school_id = m.school_id and x.email = public.current_email()), 'the office')
    where id = p_id;
  elsif p_to in ('office', 'accountant', 'sort', 'junk') then
    update public.school_mail set role = case when p_to in ('office', 'accountant') then p_to end, sorted = true, moved_at = now(),
      kind = case when p_to = 'junk' then 'junk' when kind = 'junk' then 'other' else kind end
    where id = p_id;
  else
    raise exception 'bad choice';
  end if;
end
$$;

-- The school's address: open (the one there is, or a first one), new (the old
-- one stops at once) or stop.
create function public.ai_mail_address(p_school uuid, p_do text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  a text;
begin
  if not public.is_school_admin(p_school) or not exists (select 1 from public.schools s where s.id = p_school and s.plan = 'premium') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if p_do = 'stop' then
    delete from public.school_inboxes where school_id = p_school;
    return null;
  end if;
  select coalesce(nullif(left(regexp_replace(split_part(lower(trim(s.name)), ' ', 1), '[^a-z]', '', 'g'), 20), ''), 'school')
    || '-' || left(replace(gen_random_uuid()::text, '-', ''), 8)
  into a from public.schools s where s.id = p_school;
  insert into public.school_inboxes (school_id, address) values (p_school, a)
  on conflict (school_id) do update set address = excluded.address, code = null, code_for = null, code_at = null, created_by = excluded.created_by, created_at = now()
    where p_do = 'new';
  select i.address into a from public.school_inboxes i where i.school_id = p_school;
  return a || '@godview.in';
end
$$;

revoke all on function public.may_see_mail(uuid, text) from public, anon, authenticated;
revoke all on function public.may_see_mail_file(text), public.ai_mail(uuid), public.ai_mail_read(uuid), public.ai_mail_move(uuid, text), public.ai_mail_address(uuid, text) from public, anon;
grant execute on function public.may_see_mail_file(text), public.ai_mail(uuid), public.ai_mail_read(uuid), public.ai_mail_move(uuid, text), public.ai_mail_address(uuid, text) to authenticated;

-- 4 am in India: old junk and long-finished email go, with their files
select cron.schedule('school-mail-clean', '30 22 * * *', $$
  select net.http_post(url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/mail-in', headers := public.push_headers(), body := '{"clean": true}'::jsonb)
$$);
