-- 1) The waiting screen shows the school's own film, so a person's request
--    also says where it is (both files are public, like on Home).
-- 2) A teacher picks their classes right after asking to join, and the
--    owner approves both at once (it took two rounds).

-- They said they don't have a class (else they're asked)
alter table public.access_requests add column no_classes boolean not null default false;

drop function public.my_access_requests();
create function public.my_access_requests()
returns table (
  id uuid, status text, created_at timestamptz, decided_at timestamptz, school_name text, logo_path text,
  name text, designation text, requested_classes jsonb,
  needs_kyc boolean, id_proof_path text, address_proof_type text, address_proof_path text, education_cert_path text,
  joining_date date, dob date, qualification text, emergency_name text, emergency_phone text,
  hero_poster_path text, hero_video_path text, no_classes boolean, school_classes jsonb
)
language sql stable security definer set search_path = '' as $$
  select r.id, r.status, r.created_at, r.decided_at, s.name, s.logo_path, r.name, r.designation, r.requested_classes,
         public.needs_kyc(r.designation), r.id_proof_path, r.address_proof_type, r.address_proof_path, r.education_cert_path,
         r.joining_date, r.dob, r.qualification, r.emergency_name, r.emergency_phone,
         s.hero_poster_path, s.hero_video_path, r.no_classes,
         case when r.status = 'pending' then coalesce(
           (select jsonb_agg(jsonb_build_object('code', g.code, 'label', g.label, 'sections', g.sections) order by g.sort, g.code)
            from public.school_grades g where g.school_id = s.id), '[]'::jsonb) end
  from public.access_requests r
  join public.schools s on s.id = r.school_id
  where r.email = public.current_email()
  order by r.created_at desc
  limit 10
$$;
revoke execute on function public.my_access_requests() from public, anon;
grant execute on function public.my_access_requests() to authenticated;

create or replace function public.update_my_access_request(p_request uuid, p_details jsonb)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.current_email();
  r public.access_requests;
  kind text;
  path text;
  picked jsonb;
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

  -- Only classes the school has, each once
  if p_details ? 'requested_classes' then
    select coalesce(jsonb_agg(distinct jsonb_build_object(
             'class', c->>'class',
             'section', coalesce(c->>'section', ''),
             'in_charge', coalesce((c->>'in_charge')::boolean, false))), '[]'::jsonb)
    into picked
    from jsonb_array_elements(p_details->'requested_classes') c
    join public.school_grades g on g.school_id = r.school_id and g.code = c->>'class'
    where coalesce(c->>'section', '') = '' or c->>'section' = any(g.sections);
  end if;

  update public.access_requests a set
    requested_classes = coalesce(picked, a.requested_classes),
    no_classes = case when jsonb_array_length(picked) > 0 then false else coalesce((p_details->>'no_classes')::boolean, a.no_classes) end,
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

drop function public.approve_access_request(uuid, public.member_role);
create function public.approve_access_request(request uuid, as_role public.member_role, classes jsonb default null)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  r public.access_requests;
  session uuid;
  ask uuid;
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

  -- Their classes. classes: the ones the owner kept. Without it (an older
  -- app, which doesn't show them) they wait as a class request instead.
  if as_role = 'teacher' and jsonb_array_length(r.requested_classes) > 0 and jsonb_array_length(coalesce(classes, r.requested_classes)) > 0 then
    select a.id into session
    from public.academic_sessions a
    where a.school_id = r.school_id
    order by (current_date between coalesce(a.starts_on, '-infinity') and coalesce(a.ends_on, 'infinity')) desc, a.name desc
    limit 1;
    if session is not null then
      insert into public.class_allocation_requests (school_id, email, session_id, classes, subjects)
      values (r.school_id, r.email, session, r.requested_classes, r.subjects)
      returning id into ask;
      if classes is not null then
        perform public.approve_class_allocation(ask, classes);
      end if;
    end if;
  end if;
end
$$;
revoke execute on function public.approve_access_request(uuid, public.member_role, jsonb) from public, anon;
grant execute on function public.approve_access_request(uuid, public.member_role, jsonb) to authenticated;
