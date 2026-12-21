-- Two ordinary payments in one transaction, so reporting, receipt allocation,
-- cancellation, and audit triggers keep using the same rules as single payments.
create table public.fee_split_requests (
  request_id uuid primary key,
  other_id uuid not null default gen_random_uuid() unique,
  student_id uuid not null,
  creator uuid not null,
  selected_dues uuid[]
);
alter table public.fee_split_requests enable row level security;
revoke all on public.fee_split_requests from public, anon, authenticated;

create function public.record_split_payment(
  p_student uuid, p_amount numeric, p_method text, p_reference text,
  p_paid_on date, p_note text, p_collected_by text, p_device jsonb,
  p_second_amount numeric, p_second_method text, p_second_reference text,
  p_dues uuid[] default null
) returns table(payment_id uuid, receipt_no text)
language plpgsql security definer set search_path = '' as $$
declare
  rid uuid := (p_device ->> 'payment_request_id')::uuid;
  pair public.fee_split_requests;
  methods text[] := array['cash','upi','cheque','card','bank_transfer'];
begin
  if rid is null or auth.uid() is null or p_paid_on is null
     or not exists (select 1 from public.students s where s.id=p_student and public.can_wide(s.school_id,'fees',2))
  then raise exception 'not allowed'; end if;
  if p_amount is null or p_second_amount is null or p_second_amount <= 0 or p_amount <= p_second_amount
     or p_amount::text in ('NaN','Infinity') or round(p_amount,2) <> p_amount or round(p_second_amount,2) <> p_second_amount
     or p_method is null or p_second_method is null or p_method = p_second_method
     or not (p_method = any(methods)) or not (p_second_method = any(methods))
     or (p_method <> 'cash' and nullif(trim(p_reference),'') is null)
     or (p_second_method <> 'cash' and nullif(trim(p_second_reference),'') is null)
  then raise exception 'invalid split'; end if;

  perform pg_advisory_xact_lock(hashtextextended(rid::text, 0));
  select * into pair from public.fee_split_requests where request_id=rid;
  if not found then
    if exists (select 1 from public.fee_payments where payment_request_id=rid)
      then raise exception 'payment request already used'; end if;
    insert into public.fee_split_requests(request_id,student_id,creator,selected_dues)
    values (rid,p_student,auth.uid(),p_dues) returning * into pair;
  elsif pair.creator <> auth.uid() or pair.student_id <> p_student or pair.selected_dues is distinct from p_dues
    then raise exception 'payment request already used';
  end if;

  return query select * from public.record_payment(p_student,p_amount-p_second_amount,p_method,p_reference,
    p_paid_on,p_note,p_collected_by,p_device,p_dues);
  return query select * from public.record_payment(p_student,p_second_amount,p_second_method,p_second_reference,
    p_paid_on,p_note,p_collected_by,jsonb_set(p_device,'{payment_request_id}',to_jsonb(pair.other_id)),p_dues);
end
$$;
revoke execute on function public.record_split_payment(uuid,numeric,text,text,date,text,text,jsonb,numeric,text,text,uuid[]) from public,anon;
grant execute on function public.record_split_payment(uuid,numeric,text,text,date,text,text,jsonb,numeric,text,text,uuid[]) to authenticated;
