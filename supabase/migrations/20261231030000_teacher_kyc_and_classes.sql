-- Teachers' KYC documents, and changing the classes they teach.
--
-- 1) Someone who asked to join finishes their request while they wait: ID
--    proof, address proof and certificate, plus a few details for their
--    staff record. A teacher can't be approved until all three are in.
-- 2) A teacher's class request is the full list of classes they teach, so
--    approving it now also takes away the ones they dropped (it only added).

alter table public.access_requests
  add column qualification text check (length(qualification) <= 200),
  add column dob date check (dob >= '1930-01-01'),
  add column emergency_name text check (length(emergency_name) <= 120),
  add column emergency_phone text check (length(emergency_phone) <= 20);

-- Which jobs need the documents: everyone the app would make a teacher (the
-- same list as roleFor in Designation.jsx and roleForJob in the phone app).
create function public.needs_kyc(designation text) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(designation, '') !~* '(admin|principal|academic|coordinator|account|cashier|fee|recept|front desk|front office)'
$$;

create function public.kyc_done(r public.access_requests) returns boolean
language sql immutable set search_path = '' as $$
  select r.id_proof_path is not null and r.address_proof_path is not null
     and r.address_proof_type is not null and r.education_cert_path is not null
$$;

revoke execute on function public.needs_kyc(text), public.kyc_done(public.access_requests) from public, anon, authenticated;

-- ------------------------------------------------ their own request ---

drop function public.my_access_requests();
create function public.my_access_requests()
returns table (
  id uuid, status text, created_at timestamptz, decided_at timestamptz, school_name text, logo_path text,
  name text, designation text, requested_classes jsonb,
  needs_kyc boolean, id_proof_path text, address_proof_type text, address_proof_path text, education_cert_path text,
  joining_date date, dob date, qualification text, emergency_name text, emergency_phone text
)
language sql stable security definer set search_path = '' as $$
  select r.id, r.status, r.created_at, r.decided_at, s.name, s.logo_path, r.name, r.designation, r.requested_classes,
         public.needs_kyc(r.designation), r.id_proof_path, r.address_proof_type, r.address_proof_path, r.education_cert_path,
         r.joining_date, r.dob, r.qualification, r.emergency_name, r.emergency_phone
  from public.access_requests r
  join public.schools s on s.id = r.school_id
  where r.email = public.current_email()
  order by r.created_at desc
  limit 10
$$;
revoke execute on function public.my_access_requests() from public, anon;
grant execute on function public.my_access_requests() to authenticated;

-- Saves one or more things on their own request while it waits. Only what
-- is in p_details changes; a file must be this person's own upload.
create function public.update_my_access_request(p_request uuid, p_details jsonb)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.current_email();
  r public.access_requests;
  kind text;
  path text;
begin
  select * into r from public.access_requests a where a.id = p_request and a.email = me and a.status = 'pending' for update;
  if me is null or r.id is null then
    raise exception 'not allowed';
  end if;

  foreach kind in array array['id_proof', 'address_proof', 'education_cert'] loop
    path := p_details->>(kind || '_path');
    if path is not null and (path !~ ('^requests/' || auth.uid()::text || '/' || kind || '\.[a-z0-9]+$')
       or not exists (select 1 from storage.objects o where o.bucket_id = 'staff-documents' and o.name = path)) then
      raise exception 'upload not found';
    end if;
  end loop;
  if (p_details->>'address_proof_type') not in ('aadhaar', 'pan', 'dl', 'passport', 'voter_id', 'other') then
    raise exception 'address proof type is not valid';
  end if;
  if (p_details->>'joining_date')::date not between date '1950-01-01' and current_date + 366 then
    raise exception 'joining date looks wrong';
  end if;
  if (p_details->>'dob')::date not between date '1930-01-01' and current_date - 365 * 15 then
    raise exception 'date of birth looks wrong';
  end if;

  update public.access_requests a set
    id_proof_path = coalesce(p_details->>'id_proof_path', a.id_proof_path),
    address_proof_path = coalesce(p_details->>'address_proof_path', a.address_proof_path),
    address_proof_type = coalesce(p_details->>'address_proof_type', a.address_proof_type),
    education_cert_path = coalesce(p_details->>'education_cert_path', a.education_cert_path),
    joining_date = case when p_details ? 'joining_date' then (p_details->>'joining_date')::date else a.joining_date end,
    dob = case when p_details ? 'dob' then (p_details->>'dob')::date else a.dob end,
    qualification = case when p_details ? 'qualification' then nullif(left(trim(p_details->>'qualification'), 200), '') else a.qualification end,
    emergency_name = case when p_details ? 'emergency_name' then nullif(left(trim(p_details->>'emergency_name'), 120), '') else a.emergency_name end,
    emergency_phone = case when p_details ? 'emergency_phone' then nullif(left(trim(p_details->>'emergency_phone'), 20), '') else a.emergency_phone end
  where a.id = r.id;
end
$$;
revoke execute on function public.update_my_access_request(uuid, jsonb) from public, anon;
grant execute on function public.update_my_access_request(uuid, jsonb) to authenticated;

-- Sending the request again (or from an older app, which sends no
-- documents) keeps what was already added.
CREATE OR REPLACE FUNCTION public.request_access(p_code text, p_full_name text, p_designation text, p_phone text, p_subjects text, p_note text, p_photo_path text, p_policy_agreed boolean, p_id_proof_path text, p_address_proof_type text, p_address_proof_path text, p_education_cert_path text, p_joining_date date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me text := public.current_email();
  uid text := auth.uid()::text;
  school uuid;
  session uuid;
  policy text;
begin
  if me is null then
    raise exception 'sign in with a verified email first';
  end if;
  if coalesce(trim(p_full_name), '') = '' then
    raise exception 'full name is required';
  end if;
  if coalesce(trim(p_designation), '') = '' then
    raise exception 'designation is required';
  end if;
  if p_joining_date is not null and (p_joining_date < date '1950-01-01' or p_joining_date > current_date + 366) then
    raise exception 'joining date looks wrong';
  end if;
  if p_photo_path is distinct from 'requests/' || uid || '.jpg'
     or not exists (select 1 from storage.objects o where o.bucket_id = 'photos' and o.name = p_photo_path) then
    raise exception 'photo is required';
  end if;

  select s.id into school
  from public.schools s
  where public.normalise_join_code(s.join_code) = public.normalise_join_code(p_code)
    and length(public.normalise_join_code(p_code)) >= 8;
  if school is null then
    return;
  end if;
  if exists (select 1 from public.school_members m where m.school_id = school and m.email = me) then
    return;
  end if;

  select s.staff_policy into policy from public.schools s where s.id = school;
  if policy is not null and trim(policy) <> '' and not coalesce(p_policy_agreed, false) then
    raise exception 'agree to the school policy first';
  end if;

  -- Documents are optional; any that are sent must be this person's own upload
  p_id_proof_path := nullif(trim(p_id_proof_path), '');
  p_address_proof_type := nullif(trim(p_address_proof_type), '');
  p_address_proof_path := nullif(trim(p_address_proof_path), '');
  p_education_cert_path := nullif(trim(p_education_cert_path), '');
  if p_id_proof_path is not null and (p_id_proof_path !~ ('^requests/' || uid || '/id_proof\.[a-z0-9]+$')
     or not exists (select 1 from storage.objects o where o.bucket_id = 'staff-documents' and o.name = p_id_proof_path)) then
    raise exception 'id proof upload not found';
  end if;
  if p_address_proof_type is not null and p_address_proof_type not in ('aadhaar', 'pan', 'dl', 'passport', 'voter_id', 'other') then
    raise exception 'address proof type is not valid';
  end if;
  if p_address_proof_path is not null and (p_address_proof_path !~ ('^requests/' || uid || '/address_proof\.[a-z0-9]+$')
     or not exists (select 1 from storage.objects o where o.bucket_id = 'staff-documents' and o.name = p_address_proof_path)) then
    raise exception 'address proof upload not found';
  end if;
  if p_address_proof_path is null then
    p_address_proof_type := null;
  end if;
  if p_education_cert_path is not null and (p_education_cert_path !~ ('^requests/' || uid || '/education_cert\.[a-z0-9]+$')
     or not exists (select 1 from storage.objects o where o.bucket_id = 'staff-documents' and o.name = p_education_cert_path)) then
    raise exception 'certificate upload not found';
  end if;

  select a.id into session
  from public.academic_sessions a
  where a.school_id = school
  order by (current_date between coalesce(a.starts_on, '-infinity') and coalesce(a.ends_on, 'infinity')) desc, a.name desc
  limit 1;

  insert into public.access_requests as r
    (school_id, email, name, designation, phone, subjects, message, session_id, photo_path,
     policy_agreed_at, id_proof_path, address_proof_type, address_proof_path, education_cert_path, joining_date)
  values (
    school, me, left(trim(p_full_name), 120), left(trim(p_designation), 80), left(trim(p_phone), 20),
    left(trim(p_subjects), 200), left(trim(p_note), 500), session, p_photo_path,
    case when coalesce(p_policy_agreed, false) then now() else null end,
    p_id_proof_path, p_address_proof_type, p_address_proof_path, p_education_cert_path, p_joining_date
  )
  on conflict (school_id, email) where status = 'pending' do update set
    name = excluded.name,
    designation = excluded.designation,
    phone = excluded.phone,
    subjects = excluded.subjects,
    message = excluded.message,
    session_id = excluded.session_id,
    photo_path = excluded.photo_path,
    policy_agreed_at = excluded.policy_agreed_at,
    id_proof_path = coalesce(excluded.id_proof_path, r.id_proof_path),
    address_proof_type = coalesce(excluded.address_proof_type, r.address_proof_type),
    address_proof_path = coalesce(excluded.address_proof_path, r.address_proof_path),
    education_cert_path = coalesce(excluded.education_cert_path, r.education_cert_path),
    joining_date = coalesce(excluded.joining_date, r.joining_date),
    created_at = now();
end
$function$;

-- --------------------------------------------------------- approving ---

create or replace function public.approve_access_request(request uuid, as_role public.member_role)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  r public.access_requests;
begin
  select * into r from public.access_requests where id = request and status = 'pending' for update;
  if r.id is null or not public.is_owner(r.school_id) then
    raise exception 'not allowed';
  end if;
  if as_role = 'owner' then
    raise exception 'owners are not added from requests';
  end if;
  if (as_role = 'teacher' or public.needs_kyc(r.designation)) and not public.kyc_done(r) then
    raise exception 'documents are missing';
  end if;

  insert into public.school_members (school_id, email, role, full_name, designation, phone, added_by)
  values (r.school_id, r.email, as_role, r.name, r.designation, r.phone, public.current_email())
  on conflict (school_id, email) do update set
    role = excluded.role, full_name = excluded.full_name, designation = excluded.designation, phone = excluded.phone;

  update public.access_requests
     set status = 'approved', decided_by = public.current_email(), decided_at = now()
   where id = r.id;
end
$$;

-- What they added goes onto their staff record when they join.
CREATE OR REPLACE FUNCTION public.member_to_employee()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  emp uuid;
  mobile text := right(regexp_replace(coalesce(new.phone, ''), '\D', '', 'g'), 10);
  placeholder text := split_part(new.email, '@', 1);
  photo text;
  joined date;
  asked public.access_requests;
  joining boolean := tg_op = 'INSERT';
  default_designation text := case new.role::text when 'teacher' then 'Teacher' when 'principal' then 'Principal' when 'accountant' then 'Accountant' when 'academic_head' then 'Academic head' when 'receptionist' then 'Receptionist' else 'Admin' end;
begin
  -- Their photo and joining date from their latest request to join
  select r.photo_path, r.joining_date into photo, joined
  from public.access_requests r
  where r.school_id = new.school_id and r.email = new.email and (r.photo_path is not null or r.joining_date is not null)
  order by r.created_at desc
  limit 1;

  -- and what they added while they waited (only when they join)
  if joining then
    select r.* into asked
    from public.access_requests r
    where r.school_id = new.school_id and r.email = new.email and r.status = 'pending'
    limit 1;
  end if;

  select e.id into emp
  from public.employees e
  where e.school_id = new.school_id
    and (lower(e.email) = new.email
      or (length(mobile) = 10 and right(regexp_replace(coalesce(e.phone, ''), '\D', '', 'g'), 10) = mobile))
  order by (lower(e.email) = new.email) desc nulls last
  limit 1;

  if emp is null then
    insert into public.employees (school_id, name, designation, phone, email, joining_date, status, photo_path)
    values (
      new.school_id,
      coalesce(nullif(trim(new.full_name), ''), placeholder),
      coalesce(nullif(trim(new.designation), ''), default_designation),
      nullif(trim(new.phone), ''),
      new.email,
      coalesce(joined, current_date),
      'active',
      photo
    )
    returning id into emp;
  elsif joining then
    update public.employees e set
      email = coalesce(e.email, new.email),
      name = coalesce(nullif(trim(new.full_name), ''), e.name),
      designation = coalesce(nullif(trim(new.designation), ''), e.designation),
      phone = coalesce(nullif(trim(new.phone), ''), e.phone),
      photo_path = coalesce(photo, e.photo_path),
      joining_date = coalesce(joined, e.joining_date),
      status = 'active',
      left_on = null,
      leaving_reason = null,
      leaving_note = null,
      exit_checklist = '{}'::jsonb
    where e.id = emp;
  else
    update public.employees e set
      email = coalesce(e.email, new.email),
      phone = coalesce(e.phone, nullif(trim(new.phone), '')),
      designation = coalesce(e.designation, nullif(trim(new.designation), '')),
      name = case when e.name = placeholder and nullif(trim(new.full_name), '') is not null then trim(new.full_name) else e.name end,
      photo_path = coalesce(e.photo_path, photo),
      status = case when e.status = 'left' then e.status else 'active' end
    where e.id = emp;
  end if;

  if asked.id is not null then
    update public.employees e set
      subjects = coalesce(nullif(asked.subjects, ''), e.subjects),
      qualification = coalesce(asked.qualification, e.qualification),
      dob = coalesce(asked.dob, e.dob),
      emergency_name = coalesce(asked.emergency_name, e.emergency_name),
      emergency_phone = coalesce(asked.emergency_phone, e.emergency_phone)
    where e.id = emp;
  end if;
  return new;
end
$function$;

-- ----------------------------------------------------------- classes ---

create or replace function public.approve_class_allocation(request uuid, classes jsonb)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  r public.class_allocation_requests;
  c jsonb;
begin
  select * into r from public.class_allocation_requests where id = request and status = 'pending' for update;
  if r.id is null or not public.is_owner(r.school_id) then
    raise exception 'not allowed';
  end if;
  if jsonb_typeof(classes) is distinct from 'array' or jsonb_array_length(classes) = 0 then
    raise exception 'pick at least one class';
  end if;

  -- The approved list is everything they teach this session
  delete from public.teacher_classes t
  where t.school_id = r.school_id and t.session_id = r.session_id and t.email = r.email
    and not exists (
      select 1 from jsonb_array_elements(classes) x
      where x->>'class' = t.class and coalesce(x->>'section', '') = coalesce(t.section, '')
    );
  update public.teacher_classes t set is_class_teacher = false
  where t.school_id = r.school_id and t.session_id = r.session_id and t.email = r.email and t.is_class_teacher
    and not exists (
      select 1 from jsonb_array_elements(classes) x
      where x->>'class' = t.class and coalesce(x->>'section', '') = coalesce(t.section, '')
        and coalesce((x->>'in_charge')::boolean, false)
    );

  for c in select * from jsonb_array_elements(classes) loop
    insert into public.teacher_classes (school_id, email, session_id, class, section)
    values (r.school_id, r.email, r.session_id, c->>'class', nullif(c->>'section', ''))
    on conflict do nothing;

    -- Class teacher, if they asked and the class doesn't have one yet
    if coalesce((c->>'in_charge')::boolean, false) and not exists (
      select 1 from public.teacher_classes t
      where t.school_id = r.school_id and t.session_id = r.session_id
        and t.class = c->>'class' and coalesce(t.section, '') = coalesce(c->>'section', '')
        and t.is_class_teacher
    ) then
      update public.teacher_classes t set is_class_teacher = true
      where t.school_id = r.school_id and t.session_id = r.session_id and t.email = r.email
        and t.class = c->>'class' and coalesce(t.section, '') = coalesce(c->>'section', '');
    end if;
  end loop;

  update public.class_allocation_requests
     set status = 'approved', decided_by = public.current_email(), decided_at = now()
   where id = r.id;
end
$$;
