-- Demi, the assistant, for everyone at a Premium school (it was owners,
-- admins and principals). On by default for every role, and the owner can
-- still switch it off for a role or a person in App access. What Demi may say
-- is decided in the concierge function: facts are read with the person's own
-- sign-in, so nobody hears more than they can already open. Parents need no
-- setting; the function checks the child is theirs.
--
-- AI insights keep to owners, admins and principals, as today.

CREATE OR REPLACE FUNCTION public.default_level(p_role text, p_area text)
 RETURNS smallint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select (case
    when p_role in ('owner', 'admin') then 2
    when p_area = 'assistant' and p_role in ('principal', 'accountant', 'academic_head', 'receptionist', 'teacher') then 2
    when p_role = 'principal' then
      case p_area when 'notices' then 2
        when 'admissions' then 1 when 'staff' then 1 when 'students' then 1 when 'attendance' then 1 when 'results' then 1
        else 0 end
    when p_role = 'accountant' then
      case p_area when 'fees' then 2
        when 'transport' then 1 when 'students' then 1 when 'notices' then 1
        else 0 end
    when p_role = 'academic_head' then
      case p_area when 'results' then 1 when 'notices' then 1 else 0 end
    when p_role = 'receptionist' then
      case p_area when 'admissions' then 2 when 'certificates' then 2 when 'students' then 2
        when 'transport' then 1 when 'notices' then 1
        else 0 end
    when p_role = 'teacher' then
      case p_area when 'attendance' then 2 when 'results' then 2 when 'notices' then 2 else 0 end
    else 0
  end)::smallint
$function$;

CREATE OR REPLACE FUNCTION public.access_level(p_school uuid, p_area text)
 RETURNS smallint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((
    select (case
      when m.role = 'owner' then 2
      when m.role::text = 'teacher' and p_area not in ('attendance', 'results', 'students', 'notices', 'assistant') then 0
      else coalesce(mp.level, rp.level, public.default_level(m.role::text, p_area))
    end)::smallint
    from public.school_members m
    left join public.member_permissions mp on mp.school_id = m.school_id and mp.email = m.email and mp.area = p_area
    left join public.role_permissions rp on rp.school_id = m.school_id and rp.role = m.role and rp.area = p_area
    where m.school_id = p_school and m.email = public.current_email()
  ), 0::smallint)
$function$;

CREATE OR REPLACE FUNCTION public.can_see_insight(p_school uuid, p_section text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select (public.is_school_admin(p_school) or public.is_principal(p_school))
    and public.can_wide(p_school, 'assistant', 1) and case p_section
    when 'fees' then public.can_wide(p_school, 'fees', 1)
    when 'transport' then public.can_wide(p_school, 'transport', 1)
    when 'staff' then public.can_wide(p_school, 'staff', 1)
    when 'results' then public.can_wide(p_school, 'results', 1)
    when 'homework' then true
    else public.is_school_admin(p_school)
  end
$function$;
