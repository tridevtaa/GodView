-- Fees page: what's owed counts active students only.
-- Inactive students and those who left no longer add to Due now, due later or
-- the number of students who owe (as on Home). Billed and collected still
-- count everyone: that money was charged and received.
-- A student with no enrolment row visible (a parent's view) counts as active.

create or replace function public.fee_session_summary(session uuid)
returns table (billed numeric, collected numeric, outstanding numeric, due_now numeric, students_due bigint)
language plpgsql stable security invoker set search_path = '' as $$
begin
  if public.is_session_admin(session) then
    return query
      select coalesce(sum(t.billed), 0), coalesce(sum(t.paid), 0),
             coalesce(sum(t.balance) filter (where coalesce(e.status, 'active') = 'active'), 0),
             coalesce(sum(t.due_now) filter (where coalesce(e.status, 'active') = 'active'), 0),
             count(*) filter (where t.due_now > 0 and coalesce(e.status, 'active') = 'active')
      from public.session_fee_totals(session) t
      left join public.student_enrolments e on e.student_id = t.student_id and e.session_id = session;
  else
    return query
      select coalesce(sum(t.billed), 0), coalesce(sum(t.paid), 0),
             coalesce(sum(t.balance) filter (where coalesce(e.status, 'active') = 'active'), 0),
             coalesce(sum(t.due_now) filter (where coalesce(e.status, 'active') = 'active'), 0),
             count(*) filter (where t.due_now > 0 and coalesce(e.status, 'active') = 'active')
      from public.fee_student_totals t
      left join public.student_enrolments e on e.student_id = t.student_id and e.session_id = session
      where t.session_id = session;
  end if;
end
$$;

-- By class: same rule, so the classes add up to Due now. students: active ones.
create or replace function public.fee_class_summary(session uuid)
returns table (class text, students bigint, billed numeric, collected numeric, due_now numeric, outstanding numeric, students_due bigint)
language sql stable security invoker set search_path = '' as $$
  with t as materialized (
    select * from public.session_fee_totals(session)
  )
  select
    e.class,
    count(*) filter (where e.status = 'active'),
    coalesce(sum(t.billed), 0),
    coalesce(sum(t.paid), 0),
    coalesce(sum(t.due_now) filter (where e.status = 'active'), 0),
    coalesce(sum(t.balance) filter (where e.status = 'active'), 0),
    count(*) filter (where t.due_now > 0 and e.status = 'active')
  from public.student_enrolments e
  left join t on t.student_id = e.student_id
  where e.session_id = session and e.status <> 'left'
  group by e.class
$$;
