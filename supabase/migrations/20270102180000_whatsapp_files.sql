-- Pictures and PDFs in the answers on WhatsApp: a payment QR, a fee receipt,
-- or anything staff pick. Godview draws the QR and the receipt on the screen of
-- whoever answers, so what goes out is what they saw. The accountant offers
-- one with the answer; the person decides.

alter table public.wa_chats add column offer jsonb; -- with the draft: { what, child, payment }

-- Staff who may read a chat may add a file to it
create function public.may_add_wa_file(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/out-[0-9a-f-]{36}\.(jpg|png|pdf)$' and public.may_see_wa_file(p_name)
$$;
revoke execute on function public.may_add_wa_file(text) from public, anon;
grant execute on function public.may_add_wa_file(text) to authenticated;
create policy "who may read a chat adds files to it" on storage.objects for insert to authenticated
  with check (bucket_id = 'school-whatsapp' and public.may_add_wa_file(name));

-- What a payment QR and the last receipts need, for the children of whoever
-- has the chat. due: what is due by today, or else what comes next; less what
-- they already sent a UTR for.
create function public.wa_kit(p_chat public.wa_chats) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'school', jsonb_build_object('name', s.name, 'logo_path', s.logo_path, 'phone', s.phone, 'address', concat_ws(', ', nullif(s.address, ''), nullif(s.city, ''), nullif(s.state, ''), nullif(s.pincode, '')),
      'upi_id', s.upi_id, 'upi_name', s.upi_name, 'upi_mcc', s.upi_mcc),
    'children', coalesce((
      select jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'class', k.class, 'admission_no', t.admission_no,
        'due', round(greatest(0, coalesce(d.now, d.next, 0) - (select coalesce(sum(u.amount), 0) from public.upi_claims u where u.student_id = k.id and u.status = 'pending')), 2),
        'by', case when d.now is null then d.day end,
        'payments', (
          select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'receipt_no', p.receipt_no, 'amount', p.amount, 'paid_on', p.paid_on, 'method', p.method, 'reference', p.reference,
            'lines', (select coalesce(jsonb_agg(jsonb_build_object('label', concat_ws(', ', h.name, b.label), 'amount', a.amount) order by b.due_date, b.label), '[]')
              from public.fee_allocations a join public.fee_invoices b on b.id = a.invoice_id left join public.fee_heads h on h.id = b.head_id where a.payment_id = p.id),
            'left', (select coalesce(sum(greatest(0, b.balance)), 0) from public.fee_allocations a join public.fee_invoice_balances b on b.id = a.invoice_id where a.payment_id = p.id))
            order by p.paid_on desc, p.created_at desc), '[]')
          from (select * from public.fee_payments q where q.student_id = k.id and q.status = 'success' order by q.paid_on desc, q.created_at desc limit 3) p)) order by k.name)
      from public.wa_children(p_chat.school_id, p_chat.phone) k
      join public.students t on t.id = k.id
      cross join lateral (
        select sum(b.balance) filter (where b.due_date is null or b.due_date <= public.ist_today()) as now,
          sum(b.balance) filter (where b.due_date = (select min(n.due_date) from public.fee_invoice_balances n where n.student_id = k.id and n.balance > 0.009 and n.due_date > public.ist_today())) as next,
          min(b.due_date) filter (where b.due_date > public.ist_today()) as day
        from public.fee_invoice_balances b where b.student_id = k.id and b.balance > 0.009
      ) d), '[]'))
  from public.schools s where s.id = p_chat.school_id
$$;
revoke execute on function public.wa_kit(public.wa_chats) from public, anon, authenticated;

-- For the one who answers: null without access to fees
create function public.wa_papers(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  c public.wa_chats;
begin
  select * into c from public.wa_chats where id = p_id;
  if c.id is null or not public.may_see_wa(c.school_id, c.role) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return case when public.can_wide(c.school_id, 'fees', 1) then public.wa_kit(c) end;
end
$$;
revoke execute on function public.wa_papers(uuid) from public, anon;
grant execute on function public.wa_papers(uuid) to authenticated;

-- For the answer that is got ready: only the accountant's
create function public.wa_offers(p_chat uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select public.wa_kit(c) from public.wa_chats c where c.id = p_chat and c.role = 'accountant'
$$;
revoke execute on function public.wa_offers(uuid) from public, anon, authenticated;
grant execute on function public.wa_offers(uuid) to service_role;

drop function public.wa_draft(uuid, uuid, text);
create function public.wa_draft(p_chat uuid, p_message uuid, p_draft text, p_offer jsonb default null) returns void
language sql security definer set search_path = '' as $$
  update public.wa_chats c set draft = p_draft, offer = p_offer
  where c.id = p_chat and c.waiting and p_message = (select m.id from public.wa_messages m where m.chat_id = p_chat order by m.at desc, m.id desc limit 1)
$$;
revoke execute on function public.wa_draft(uuid, uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.wa_draft(uuid, uuid, text, jsonb) to service_role;

create or replace function public.wa_chat(p_id uuid) returns jsonb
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
    'waiting', c.waiting, 'stopped', c.stopped, 'draft', c.draft, 'offer', case when c.draft is not null then c.offer end, 'until', c.last_in + interval '24 hours', 'sign', public.wa_sign(c.school_id, c.role),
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

drop function public.wa_reply(uuid, uuid, text);
create function public.wa_reply(p_id uuid, p_last uuid, p_body text, p_file jsonb default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.wa_chats := public.wa_mine(p_id, p_last);
  words text := trim(coalesce(p_body, ''));
  sign text := public.wa_sign(c.school_id, c.role);
  path text := p_file ->> 'path';
  called text := left(trim(regexp_replace(coalesce(p_file ->> 'name', ''), '[/\\[:cntrl:]]', ' ', 'g')), 80);
  sort text;
begin
  -- With a file the words are its caption, which WhatsApp keeps shorter
  if length(words) not between (case when p_file is null then 1 else 0 end) and 2000 then
    raise exception 'bad message';
  end if;
  if p_file is not null then
    if length(words) + length(sign) > 1000 then
      raise exception 'too long';
    end if;
    select case when o.metadata ->> 'mimetype' in ('image/jpeg', 'image/png') and (o.metadata ->> 'size')::bigint <= 5242880 then 'image'
      when o.metadata ->> 'mimetype' = 'application/pdf' and (o.metadata ->> 'size')::bigint <= 16777216 then 'document' end
    into sort from storage.objects o
    where o.bucket_id = 'school-whatsapp' and o.name = path and path like c.school_id || '/' || c.id || '/out-%';
    if sort is null or called = '' or exists (select 1 from public.wa_messages m where m.chat_id = c.id and m.file ->> 'path' = path) then
      raise exception 'bad file';
    end if;
  end if;
  if c.last_in is null or c.last_in < now() - interval '24 hours' then
    raise exception 'too late';
  end if;
  if not exists (select 1 from public.wa_numbers n join public.schools s on s.id = n.school_id where n.id = c.number_id and n.state = 'on' and s.plan = 'premium') then
    raise exception 'number off';
  end if;
  insert into public.wa_messages (chat_id, school_id, out, role, kind, file, body, state, by_email, by_name, at)
  values (c.id, c.school_id, true, c.role, coalesce(sort, 'text'), case when sort is not null then jsonb_build_object('name', called, 'path', path) end,
    concat_ws(E'\n\n', nullif(words, ''), sign), 'queued', public.current_email(),
    coalesce((select nullif(trim(m.full_name), '') from public.school_members m where m.school_id = c.school_id and m.email = public.current_email()), 'the office'), clock_timestamp());
  update public.wa_chats set waiting = false, draft = null, last_at = now() where id = c.id;
  perform public.wa_go();
end
$$;
revoke execute on function public.wa_reply(uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.wa_reply(uuid, uuid, text, jsonb) to authenticated;

drop function public.wa_take(int);
create function public.wa_take(p_many int) returns table (id uuid, number_id text, phone text, user_id text, body text, job text, version int, vars jsonb, tries int, kind text, file jsonb)
language sql security definer set search_path = '' as $$
  with t as (
    select m.id from public.wa_messages m join public.wa_chats c on c.id = m.chat_id join public.wa_numbers n on n.id = c.number_id and n.state = 'on'
    where m.state = 'queued' and m.after <= now()
    order by m.job is not null, m.at limit p_many
    for update of m skip locked
  ), u as (
    update public.wa_messages m set state = 'sending', tries = m.tries + 1, moved_at = now() from t where m.id = t.id returning m.*
  )
  select u.id, c.number_id, c.phone, c.user_id, u.body, u.job, u.version, u.vars, u.tries, u.kind, u.file from u join public.wa_chats c on c.id = u.chat_id
$$;
revoke execute on function public.wa_take(int) from public, anon, authenticated;
grant execute on function public.wa_take(int) to service_role;

-- Files that were added and never sent, a day on
create function public.wa_strays() returns setof text
language sql stable security definer set search_path = '' as $$
  select o.name from storage.objects o
  where o.bucket_id = 'school-whatsapp' and o.name like '%/out-%' and o.created_at < now() - interval '1 day'
    and not exists (select 1 from public.wa_messages m where m.chat_id::text = split_part(o.name, '/', 2) and m.file ->> 'path' = o.name)
  limit 500
$$;
revoke execute on function public.wa_strays() from public, anon, authenticated;
grant execute on function public.wa_strays() to service_role;
