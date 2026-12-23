drop function public.lookup_join_code(text);

create function public.lookup_join_code(code text)
returns table (school_name text, logo_path text, staff_policy text, session_name text, classes jsonb, hero_poster_path text)
language sql stable security definer set search_path = '' as $$
  with school as (
    select s.id, s.name, s.logo_path, s.staff_policy, s.hero_poster_path
    from public.schools s
    where public.normalise_join_code(s.join_code) = public.normalise_join_code(code)
      and length(public.normalise_join_code(code)) >= 8
  ),
  session as (
    select a.id, a.name
    from public.academic_sessions a, school
    where a.school_id = school.id
    order by (current_date between coalesce(a.starts_on, '-infinity') and coalesce(a.ends_on, 'infinity')) desc, a.name desc
    limit 1
  )
  select
    school.name,
    school.logo_path,
    school.staff_policy,
    session.name,
    coalesce(
      (
        select jsonb_agg(jsonb_build_object('class', c.class, 'section', c.section) order by c.class, c.section)
        from (
          select distinct e.class, coalesce(e.section, '') as section
          from public.student_enrolments e, session
          where e.session_id = session.id and e.class <> ''
        ) c
      ),
      '[]'::jsonb
    ), school.hero_poster_path
  from school left join session on true
$$;

revoke execute on function public.lookup_join_code(text) from public, anon;
grant execute on function public.lookup_join_code(text) to authenticated;
