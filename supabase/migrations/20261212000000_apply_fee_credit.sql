-- Money received but not set against any due is used for the dues.
--
-- A payment only paid dues that existed when it was recorded. Collected
-- before the student's dues were made (a new admission), or more than was
-- due, the rest sat as credit, and the dues made later still showed as
-- outstanding though the money was in.
--
-- Now: a new due takes any such credit straight away (oldest payment
-- first), and every student's credit is used for their open dues once
-- below. apply_fee_credit lets a fee editor do it from the Fees tab.

-- Sets a student's unused money against their open dues (oldest first),
-- or only against p_only. Returns how much was used.
create function public.fee_use_credit(p_student uuid, p_only uuid default null) returns numeric
language plpgsql security definer set search_path = '' as $$
declare
  pay record;
  due record;
  left_over numeric;
  take numeric;
  used numeric := 0;
begin
  for pay in
    select p.id, p.school_id, p.amount - coalesce((select sum(a.amount) from public.fee_allocations a where a.payment_id = p.id), 0) as unused
    from public.fee_payments p
    where p.student_id = p_student and p.status = 'success'
    order by p.paid_on, p.created_at
  loop
    continue when pay.unused <= 0;
    left_over := pay.unused;
    for due in
      select b.id, b.balance from public.fee_invoice_balances b
      where b.student_id = p_student and b.balance > 0 and (p_only is null or b.id = p_only)
      order by b.due_date nulls first, b.created_at
    loop
      exit when left_over <= 0;
      take := least(left_over, due.balance);
      insert into public.fee_allocations (payment_id, invoice_id, school_id, amount)
      values (pay.id, due.id, pay.school_id, take)
      on conflict (payment_id, invoice_id) do update set amount = public.fee_allocations.amount + excluded.amount;
      left_over := left_over - take;
      used := used + take;
    end loop;
  end loop;
  return used;
end
$$;
revoke execute on function public.fee_use_credit(uuid, uuid) from public, anon, authenticated;

create function public.fee_invoice_use_credit() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.amount - new.concession > 0 then
    perform public.fee_use_credit(new.student_id, new.id);
  end if;
  return null;
end
$$;
revoke execute on function public.fee_invoice_use_credit() from public, anon, authenticated;

create trigger fee_invoices_use_credit after insert on public.fee_invoices
  for each row execute function public.fee_invoice_use_credit();

-- The Fees tab's button: fee editors only
create function public.apply_fee_credit(p_student uuid) returns numeric
language plpgsql security definer set search_path = '' as $$
declare
  sch uuid;
begin
  select school_id into sch from public.students where id = p_student;
  if sch is null or not public.can_wide(sch, 'fees', 2) then
    raise exception 'not allowed';
  end if;
  perform 1 from public.fee_invoices where student_id = p_student for update;
  return public.fee_use_credit(p_student);
end
$$;
revoke execute on function public.apply_fee_credit(uuid) from public, anon;
grant execute on function public.apply_fee_credit(uuid) to authenticated;

-- Once now: everyone with money in hand and dues open
select public.fee_use_credit(s.student_id)
from (
  select distinct p.student_id from public.fee_payments p
  where p.status = 'success'
    and p.amount > coalesce((select sum(a.amount) from public.fee_allocations a where a.payment_id = p.id), 0)
) s;
