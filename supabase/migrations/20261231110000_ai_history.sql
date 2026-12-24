-- One of the AI staff's own page: since when they've worked here, what this
-- month came to, and everything approved lately with what happened after it
-- (parents who replied, fees paid, enquiries registered, staff checked in).
-- Only facts from the school's own records, and only the jobs this person may
-- see (ai_may).
create function public.ai_history(p_school uuid, p_role text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  month_start timestamptz := date_trunc('month', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata';
begin
  if not public.runs_school(p_school) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return (
    with logs as materialized (
      select l.id, l.job, l.people, l.students, l.recipients, l.approved_name, l.created_at as at, j.kind
      from public.ai_employee_log l
      join public.ai_jobs() j on j.job = l.job
      where l.school_id = p_school and j.role = p_role and public.ai_may(p_school, l.job)
        and l.created_at > least(month_start, now() - interval '60 days')
    ),
    -- What came of it, one row per person it worked for
    results as materialized (
      select distinct l.id, l.at, 'replied' as what, m.student_id::text as who, null::uuid as payment, null::numeric as amount
      from logs l join public.messages m on m.school_id = p_school and m.student_id = any (l.students)
      where l.job in ('absent', 'stops') and m.from_parent and m.created_at between l.at and l.at + interval '7 days'
      union all
      select l.id, l.at, 'paid', p.student_id::text, p.id, p.amount
      from logs l join public.fee_payments p on p.school_id = p_school and p.student_id = any (l.students)
      where l.job in ('fees', 'due') and p.status = 'success' and p.created_at between l.at and l.at + interval '30 days'
        and p.paid_on >= (l.at at time zone 'Asia/Kolkata')::date
      union all
      select l.id, l.at, 'registered', a.id::text, null, null
      from logs l join public.admissions a on a.school_id = p_school and a.id::text = any (l.people)
      where l.job in ('enquiries', 'winback') and a.stage in ('registered', 'admitted')
        and greatest(a.registered_on, a.admitted_on) >= (l.at at time zone 'Asia/Kolkata')::date
      union all
      select l.id, l.at, 'arrived', k.email, null, null
      from logs l join public.staff_checkins k on k.school_id = p_school and k.email = any (l.people)
      where l.job = 'checkin' and k.day = (l.at at time zone 'Asia/Kolkata')::date and k.in_at > l.at
    )
    select jsonb_build_object(
      'since', (select x.started_at from public.ai_staff x where x.school_id = p_school and x.role = p_role and x.status = 'working'),
      'month', jsonb_build_object(
        'done', (select count(*) from logs where at >= month_start),
        'people', (select count(distinct w) from logs, unnest(people) w where at >= month_start),
        'replied', (select count(distinct who) from results where what = 'replied' and at >= month_start),
        'registered', (select count(distinct who) from results where what = 'registered' and at >= month_start),
        'arrived', (select count(distinct (id, who)) from results where what = 'arrived' and at >= month_start),
        'paid', (select coalesce(round(sum(amount)), 0) from (select distinct payment, amount from results where what = 'paid' and at >= month_start) y)
      ),
      'done', (
        select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'job', l.job, 'count', l.recipients, 'by', l.approved_name, 'at', l.at,
          'names', n.names, 'good', r.good, 'rupees', r.rupees) order by l.at desc), '[]')
        from (select * from logs order by at desc limit 50) l
        cross join lateral (
          select count(distinct x.who) as good, round(sum(x.amount)) as rupees from results x where x.id = l.id
        ) r
        cross join lateral (
          select coalesce(jsonb_agg(z.name order by z.ord), '[]') as names
          from (
            select w.ord, coalesce(st.name, v.name, a.name, 'Bus ' || b.number, nullif(trim(m.full_name), '')) as name
            from unnest(l.people) with ordinality w (id, ord)
            left join public.students st on l.kind = 'parents' and st.id::text = w.id and st.school_id = p_school
            left join public.visitors v on l.kind = 'visitors' and v.id::text = w.id and v.school_id = p_school
            left join public.admissions a on l.kind = 'families' and a.id::text = w.id and a.school_id = p_school
            left join public.buses b on l.job = 'papers' and b.id::text = w.id and b.school_id = p_school
            left join public.school_members m on l.kind = 'staff' and m.school_id = p_school and m.email = w.id
            where w.ord <= 3
          ) z where z.name is not null
        ) n
      )
    )
  );
end
$$;
revoke all on function public.ai_history(uuid, text) from public, anon;
grant execute on function public.ai_history(uuid, text) to authenticated;
