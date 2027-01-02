-- The school's WhatsApp as a proper inbox: who waits, who was answered lately,
-- and a notification that says who wrote and what, and opens that chat.

-- A message in a few words
create function public.wa_says(p_kind text, p_body text) returns text
language sql immutable set search_path = '' as $$
  select case when p_body <> '' then left(p_body, 160) else case p_kind when 'image' then 'Photo' when 'audio' then 'Voice message' when 'video' then 'Video' when 'document' then 'Document' else 'Message' end end
$$;
revoke execute on function public.wa_says(text, text) from public, anon, authenticated;

create or replace function public.wa_box(p_school uuid) returns jsonb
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
    -- Answered lately, to look back at and to write in again
    'recent', (
      select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'role', c.at_work, 'name', w.name, 'sub', w.sub, 'at', l.at, 'ours', l.out, 'state', l.state, 'says', public.wa_says(l.kind, l.body)) order by l.at desc), '[]')
      from (
        select x.*, (select a.role from public.ai_staff a where a.school_id = p_school and a.role = x.role and a.status = 'working') as at_work
        from public.wa_chats x
        where x.school_id = p_school and not x.waiting and x.last_in > now() - interval '30 days' and public.may_see_wa(p_school, x.role)
        order by x.last_at desc limit 50
      ) c
      cross join lateral public.wa_who((select y from public.wa_chats y where y.id = c.id)) w
      cross join lateral (select m.at, m.out, m.state, m.kind, m.body from public.wa_messages m where m.chat_id = c.id and m.job is distinct from 'brief' order by m.at desc, m.id desc limit 1) l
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

-- For the badge and the note that slides in while Godview is open: how many
-- wait, and the newest of them. Null while the school has no number.
create function public.wa_news(p_school uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  boss boolean := public.is_school_admin(p_school);
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.wa_numbers n join public.schools s on s.id = n.school_id where n.school_id = p_school and n.state = 'on' and s.plan = 'premium') then
    return null;
  end if;
  return (
    with mine as (
      select x.id, x.last_in from public.wa_chats x
      where x.school_id = p_school and x.waiting and public.may_see_wa(p_school, x.role)
        and (boss or exists (select 1 from public.ai_staff a where a.school_id = p_school and a.role = x.role and a.status = 'working'))
    )
    select jsonb_build_object('count', (select count(*) from mine), 'newest', (
      select jsonb_build_object('id', c.id, 'message', m.id, 'role', c.role, 'name', w.name, 'says', public.wa_says(m.kind, m.body))
      from public.wa_chats c
      cross join lateral public.wa_who(c) w
      cross join lateral (select i.id, i.kind, i.body from public.wa_messages i where i.chat_id = c.id and not i.out order by i.at desc, i.id desc limit 1) m
      where c.id = (select n.id from mine n order by n.last_in desc nulls last limit 1)
    ))
  );
end
$$;
revoke execute on function public.wa_news(uuid) from public, anon;
grant execute on function public.wa_news(uuid) to authenticated;

-- Told once when someone starts waiting, as the Inbox's messages are: who
-- wrote, and what
create or replace function public.wa_push(p_chat uuid) returns table (sub_endpoint text, sub_p256dh text, sub_auth text, title text, body text, url text, platform text)
language plpgsql security definer set search_path = '' as $$
declare
  c public.wa_chats;
  who text;
  says text;
begin
  update public.wa_chats x set told = true where x.id = p_chat and x.waiting and not x.told returning * into c;
  if c.id is null then
    return;
  end if;
  select w.name into who from public.wa_who(c) w;
  select public.wa_says(m.kind, m.body) into says from public.wa_messages m where m.chat_id = c.id and not m.out order by m.at desc, m.id desc limit 1;
  return query
  select d.endpoint, d.p256dh, d.auth, who || ' on WhatsApp', says, '/?go=ai-employee&chat=' || c.id, d.platform
  from public.school_members m join public.staff_devices() d on d.email = lower(m.email)
  where m.school_id = c.school_id and m.role::text in ('owner', 'admin');
end
$$;
