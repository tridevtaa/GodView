-- Use the same active family links as the parent app. Match by primary key
-- before checking parent permissions so badge refreshes scale with family size.
create or replace function public.parent_unread()
returns table (student_id uuid, section text, unread bigint, seen_at timestamptz)
language sql stable security invoker set search_path = '' as $$
  with kids as materialized (
    select s.id, s.school_id
    from public.students s
    where s.id = any (array(
      select (kid ->> 'id')::uuid
      from public.my_guardian_profile() g
      cross join lateral jsonb_array_elements(g.children) as kid
    ))
    and public.is_parent_of(s.id)
  ),
  sections as (
    select k.id as student_id, k.school_id, x.section, ps.seen_at
    from kids k
    cross join (values ('fees'), ('results'), ('homework'), ('inbox'), ('notices'), ('datesheet')) as x (section)
    left join public.parent_seen ps
      on ps.student_id = k.id and ps.section = x.section and ps.phone = public.current_phone()
  )
  select
    s.student_id,
    s.section,
    case s.section
      when 'results' then (
        select count(*) from public.exam_results r
        where r.student_id = s.student_id and r.updated_at > coalesce(s.seen_at, '-infinity'))
      when 'fees' then (
        select count(*) from public.fee_invoices i
        where i.student_id = s.student_id and i.created_at > coalesce(s.seen_at, '-infinity'))
        + (
        select count(*) from public.fee_payments p
        where p.student_id = s.student_id and p.created_at > coalesce(s.seen_at, '-infinity'))
      when 'homework' then (
        select count(*) from public.child_homework(s.student_id) h
        where h.created_at > coalesce(s.seen_at, '-infinity'))
      when 'notices' then (
        select count(*) from public.notices n
        where n.school_id = s.school_id and n.for_parents
          and n.created_at > coalesce(s.seen_at, '-infinity'))
      when 'datesheet' then (
        select count(*) from public.child_datesheet(s.student_id) d
        where d.created_at > coalesce(s.seen_at, '-infinity'))
        + (
        select count(*) from public.child_syllabus(s.student_id) y
        where y.created_at > coalesce(s.seen_at, '-infinity'))
      else (
        select count(*) from public.messages m
        where m.student_id = s.student_id and not m.from_parent
          and m.created_at > coalesce(s.seen_at, '-infinity'))
        + (
        select count(*) from public.parent_requests q
        where q.student_id = s.student_id and q.handled_at is not null
          and q.handled_at > coalesce(s.seen_at, '-infinity'))
    end,
    s.seen_at
  from sections s
$$;
