-- Staff sign-up: ID proof, address proof and the education / employment
-- certificate become optional. Anything sent is still checked to be the
-- person's own upload. Same function as 20261108000000, only the document
-- checks change.

create or replace function public.request_access(
  p_code text,
  p_full_name text,
  p_designation text,
  p_phone text,
  p_subjects text,
  p_note text,
  p_photo_path text,
  p_policy_agreed boolean,
  p_id_proof_path text,
  p_address_proof_type text,
  p_address_proof_path text,
  p_education_cert_path text,
  p_joining_date date
) returns void
language plpgsql security definer set search_path = '' as $$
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

  insert into public.access_requests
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
    id_proof_path = excluded.id_proof_path,
    address_proof_type = excluded.address_proof_type,
    address_proof_path = excluded.address_proof_path,
    education_cert_path = excluded.education_cert_path,
    joining_date = excluded.joining_date,
    created_at = now();
end
$$;
