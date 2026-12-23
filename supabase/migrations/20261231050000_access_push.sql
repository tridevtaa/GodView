-- Owners hear about a request to join as it arrives, and again when a
-- teacher's documents are all in (they can't be approved before that).
-- A trigger asks the push-message function, as cancelled payments do.
alter table public.access_requests add column pushed smallint not null default 0; -- 1: told it arrived, 2: told it can be approved

create function public.access_push(p_request uuid)
returns table (sub_endpoint text, sub_p256dh text, sub_auth text, title text, body text, url text, platform text)
language plpgsql security definer set search_path = '' as $$
declare
  r public.access_requests;
  before smallint;
  stage smallint;
  school text;
begin
  select * into r from public.access_requests x where x.id = p_request and x.status = 'pending' for update;
  if r.id is null then
    return;
  end if;
  before := r.pushed;
  stage := case when not public.needs_kyc(r.designation) or public.kyc_done(r) then 2 else 1 end;
  if before >= stage then
    return;
  end if;
  update public.access_requests x set pushed = stage where x.id = r.id;
  select s.name into school from public.schools s where s.id = r.school_id;

  return query
  select d.endpoint, d.p256dh, d.auth,
    case when before = 0 then 'New Join Request' else 'Ready to Approve' end,
    left(case when before = 0 then r.name || ' wants to join ' || school || ' as ' || r.designation
         else r.name || '’s documents are in (' || school || ')' end, 180),
    '/?go=access', d.platform
  from public.staff_devices() d
  join public.school_members sm on lower(sm.email) = d.email
  where sm.school_id = r.school_id and sm.role::text = 'owner';
end
$$;
revoke execute on function public.access_push(uuid) from public, anon, authenticated;
grant execute on function public.access_push(uuid) to service_role;

create function public.push_access_request() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and (public.kyc_done(old) or not public.kyc_done(new)) then
    return null;
  end if;
  perform net.http_post(
    url := 'https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/push-message',
    headers := public.push_headers(),
    body := jsonb_build_object('access', new.id)
  );
  return null;
exception when others then
  -- A notification must never stop the request itself
  return null;
end
$$;
revoke execute on function public.push_access_request() from public, anon, authenticated;

create trigger access_requests_push
after insert or update of id_proof_path, address_proof_path, address_proof_type, education_cert_path on public.access_requests
for each row when (new.status = 'pending') execute function public.push_access_request();
