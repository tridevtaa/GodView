-- 1. Transport concession: set once on a student for a session, in rupees
--    or a percentage, with a remark. It goes on every transport due of that
--    session that nothing has been paid against, and on transport dues
--    created later (Create dues, a new bus stop). Each due keeps it as an
--    ordinary concession, remark "Transport concession: <remark>", so the
--    fee report, the Fees tab and the balances all see it as before.
--    A concession typed on one due by hand is left alone.
-- 2. Siblings: students linked as brothers and sisters. Linked students
--    share a sibling_group, so linking A with B, then B with C, makes all
--    three siblings of each other.

-- ------------------------------------------------- transport concession ---

alter table public.student_enrolments
  add column transport_concession numeric(12, 2) check (transport_concession is null or transport_concession > 0),
  add column transport_concession_kind text check (transport_concession_kind is null or transport_concession_kind in ('amount', 'percent')),
  add column transport_concession_reason text check (transport_concession_reason is null or length(transport_concession_reason) <= 160),
  add constraint student_enrolments_transport_concession_pct check (transport_concession_kind is distinct from 'percent' or transport_concession <= 100);

-- A transport fee: named like one (as the app's isTransport), or charged by
-- bus stop in that session.
create function public.is_transport_head(p_head uuid, p_session uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.fee_heads h where h.id = p_head and h.name ~* '(transport|\mbus\M|\mvan\M|conveyance)')
    or exists (select 1 from public.fee_schedule f where f.session_id = p_session and f.head_id = p_head and f.stop_id is not null)
$$;
revoke execute on function public.is_transport_head(uuid, uuid) from public, anon;

-- What the concession takes off one due
create function public.transport_concession_on(p_amount numeric, p_kind text, p_value numeric) returns numeric
language sql immutable set search_path = '' as $$
  select case
    when p_value is null or p_value <= 0 or p_amount <= 0 then 0
    when p_kind = 'percent' then least(p_amount, round(p_amount * p_value / 100, 2))
    else least(p_amount, p_value)
  end
$$;

create function public.transport_concession_tag(p_reason text) returns text
language sql immutable set search_path = '' as $$
  select left('Transport concession: ' || coalesce(nullif(trim(p_reason), ''), 'given'), 200)
$$;

-- New transport dues get the student's concession. A due whose amount
-- changes (a new stop's fee) has it worked out again.
create function public.fee_apply_transport_concession() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  enr public.student_enrolments;
begin
  if new.period = 'opening' or new.period like 'misc-%' then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if new.amount is not distinct from old.amount or coalesce(old.concession_reason, '') not like 'Transport concession:%'
       or new.concession is distinct from old.concession then
      return new;
    end if;
  elsif new.concession > 0 then
    return new; -- given on purpose
  end if;
  select * into enr from public.student_enrolments where student_id = new.student_id and session_id = new.session_id;
  if tg_op = 'INSERT' and (enr.transport_concession is null or not public.is_transport_head(new.head_id, new.session_id)) then
    return new;
  end if;
  new.concession := public.transport_concession_on(new.amount, enr.transport_concession_kind, enr.transport_concession);
  new.concession_reason := case when new.concession > 0 then public.transport_concession_tag(enr.transport_concession_reason) end;
  return new;
end
$$;

-- Runs before fee_invoices_concession_remark (triggers go in name order),
-- so the remark is there when that one checks for it.
create trigger fee_invoices_apply_transport_concession before insert or update of amount on public.fee_invoices
  for each row execute function public.fee_apply_transport_concession();

-- Only fee editors change it (the enrolment row is otherwise edited by
-- whoever edits student details).
create function public.guard_transport_concession() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (new.transport_concession, new.transport_concession_kind, new.transport_concession_reason)
       is distinct from (old.transport_concession, old.transport_concession_kind, old.transport_concession_reason)
     and public.current_email() is not null and not public.can_wide(new.school_id, 'fees', 2) then
    raise exception 'not allowed';
  end if;
  return new;
end
$$;

create trigger student_enrolments_guard_transport_concession before update on public.student_enrolments
  for each row execute function public.guard_transport_concession();

-- Set (or, with 0, remove) a student's transport concession for a session,
-- and put it on their unpaid transport dues. Returns how many dues changed.
create function public.set_transport_concession(p_student uuid, p_session uuid, p_kind text, p_value numeric, p_reason text)
returns int
language plpgsql security definer set search_path = '' as $$
declare
  enr public.student_enrolments;
  v numeric := coalesce(p_value, 0);
  r text := nullif(trim(p_reason), '');
  inv record;
  off numeric;
  changed int := 0;
begin
  select * into enr from public.student_enrolments where student_id = p_student and session_id = p_session;
  if enr.student_id is null or not public.can_wide(enr.school_id, 'fees', 2) then
    raise exception 'not allowed';
  end if;
  if v < 0 or (v > 0 and p_kind not in ('amount', 'percent')) or (p_kind = 'percent' and v > 100) then
    raise exception 'bad-concession' using errcode = 'P0001';
  end if;
  if v > 0 and r is null then
    raise exception 'concession-reason' using errcode = 'P0001', hint = 'Add a remark saying why the concession is given.';
  end if;

  update public.student_enrolments
  set transport_concession = nullif(v, 0),
      transport_concession_kind = case when v > 0 then p_kind end,
      transport_concession_reason = case when v > 0 then left(r, 160) end
  where student_id = p_student and session_id = p_session;

  for inv in
    select i.* from public.fee_invoices i
    where i.student_id = p_student and i.session_id = p_session
      and i.period <> 'opening' and i.period not like 'misc-%'
      and public.is_transport_head(i.head_id, p_session)
      -- nothing paid against it
      and not exists (
        select 1 from public.fee_allocations fa join public.fee_payments p on p.id = fa.payment_id and p.status = 'success'
        where fa.invoice_id = i.id
      )
      -- no concession typed on it by hand
      and (i.concession = 0 or coalesce(i.concession_reason, '') like 'Transport concession:%')
  loop
    off := public.transport_concession_on(inv.amount, p_kind, v);
    if off is distinct from inv.concession or (off > 0 and inv.concession_reason is distinct from public.transport_concession_tag(r)) then
      update public.fee_invoices
      set concession = off, concession_reason = case when off > 0 then public.transport_concession_tag(r) end
      where id = inv.id;
      changed := changed + 1;
    end if;
  end loop;
  return changed;
end
$$;
revoke execute on function public.set_transport_concession(uuid, uuid, text, numeric, text) from public, anon;
grant execute on function public.set_transport_concession(uuid, uuid, text, numeric, text) to authenticated;

-- ------------------------------------------------------------- siblings ---

alter table public.students add column sibling_group uuid;
create index students_sibling_group on public.students (sibling_group) where sibling_group is not null;

-- A student's siblings (ids). Read with the caller's own access.
create function public.student_siblings(p_student uuid) returns setof uuid
language sql stable set search_path = '' as $$
  select s2.id from public.students s1
  join public.students s2 on s2.sibling_group = s1.sibling_group and s2.id <> s1.id
  where s1.id = p_student
$$;

-- Link two students as siblings (and with each other's siblings).
create function public.link_sibling(p_student uuid, p_other uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  a public.students;
  b public.students;
  g uuid;
begin
  select * into a from public.students where id = p_student;
  select * into b from public.students where id = p_other;
  if a.id is null or b.id is null or a.id = b.id or a.school_id <> b.school_id
     or not public.can_wide(a.school_id, 'students', 2) then
    raise exception 'not allowed';
  end if;
  g := coalesce(a.sibling_group, b.sibling_group, gen_random_uuid());
  update public.students set sibling_group = g
  where school_id = a.school_id
    and (id in (a.id, b.id) or sibling_group in (a.sibling_group, b.sibling_group));
end
$$;

-- Take a student out of their siblings. A sibling left alone isn't linked
-- to anyone any more.
create function public.unlink_sibling(p_student uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  a public.students;
begin
  select * into a from public.students where id = p_student;
  if a.id is null or not public.can_wide(a.school_id, 'students', 2) then
    raise exception 'not allowed';
  end if;
  if a.sibling_group is null then
    return;
  end if;
  update public.students set sibling_group = null where id = a.id;
  if (select count(*) from public.students where sibling_group = a.sibling_group) = 1 then
    update public.students set sibling_group = null where sibling_group = a.sibling_group;
  end if;
end
$$;

revoke execute on function public.link_sibling(uuid, uuid) from public, anon;
revoke execute on function public.unlink_sibling(uuid) from public, anon;
grant execute on function public.link_sibling(uuid, uuid) to authenticated;
grant execute on function public.unlink_sibling(uuid) to authenticated;
