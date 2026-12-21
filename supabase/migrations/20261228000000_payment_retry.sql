-- Older clients and UPI approvals keep the existing RPC signature.
-- New clients supply one request UUID per collection in the device envelope.
alter table public.fee_payments add column payment_request_id uuid;
create unique index fee_payments_request_id on public.fee_payments(payment_request_id)
  where payment_request_id is not null;

create or replace function public.record_payment(
  p_student uuid,
  p_amount numeric,
  p_method text,
  p_reference text,
  p_paid_on date,
  p_note text,
  p_collected_by text,
  p_device jsonb default null,
  p_dues uuid[] default null
)
returns table (payment_id uuid, receipt_no text)
language plpgsql security definer set search_path = '' as $$
declare
  request_id uuid := (p_device ->> 'payment_request_id')::uuid;
  previous public.fee_payments;
  s public.students;
  pid uuid;
  rno text;
  remaining numeric := p_amount;
  due record;
  take numeric;
begin
  select * into s from public.students where id = p_student;
  if s.id is null or not public.can_wide(s.school_id, 'fees', 2) then
    raise exception 'not allowed';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'amount must be more than zero';
  end if;
  if coalesce(trim(p_collected_by), '') = '' then
    raise exception 'say who collected it';
  end if;
  if request_id is not null then
    -- Serialize concurrent retries before allocating a receipt or touching dues.
    perform pg_advisory_xact_lock(hashtextextended(request_id::text, 0));
    select * into previous from public.fee_payments p where p.payment_request_id = request_id;
    if found then
      if previous.student_id is distinct from p_student
         or previous.received_by is distinct from public.current_email()
         or previous.amount is distinct from p_amount
         or previous.method is distinct from p_method
         or previous.reference is distinct from nullif(trim(p_reference), '')
         or previous.paid_on is distinct from coalesce(p_paid_on, current_date)
         or previous.collected_by is distinct from left(trim(p_collected_by), 80)
         or previous.note is distinct from nullif(trim(p_note), '') then
        raise exception 'payment request already used';
      end if;
      return query select previous.id, previous.receipt_no;
      return;
    end if;
  end if;
  perform set_config('godview.device', coalesce((p_device - 'payment_request_id')::text, ''), true);

  -- Serialise payments for this student so two at once can't pay the same due.
  perform 1 from public.fee_invoices where student_id = p_student for update;

  rno := public.next_receipt_no(s.school_id);
  insert into public.fee_payments (school_id, student_id, amount, method, reference, paid_on, receipt_no, received_by, note, collected_by, payment_request_id)
  values (s.school_id, p_student, p_amount, p_method, nullif(trim(p_reference), ''), coalesce(p_paid_on, current_date),
          rno, public.current_email(), nullif(trim(p_note), ''), left(trim(p_collected_by), 80), request_id)
  returning id into pid;

  -- The chosen dues first, then the rest; each group oldest first
  for due in
    select b.id, b.balance
    from public.fee_invoice_balances b
    where b.student_id = p_student and b.balance > 0
    order by (p_dues is not null and b.id = any (p_dues)) desc, b.due_date nulls first, b.created_at
  loop
    exit when remaining <= 0;
    take := least(remaining, due.balance);
    insert into public.fee_allocations (payment_id, invoice_id, school_id, amount)
    values (pid, due.id, s.school_id, take);
    remaining := remaining - take;
  end loop;

  return query select pid, rno;
end
$$;

revoke execute on function public.record_payment(uuid, numeric, text, text, date, text, text, jsonb, uuid[]) from public, anon;
grant execute on function public.record_payment(uuid, numeric, text, text, date, text, text, jsonb, uuid[]) to authenticated;
