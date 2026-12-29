-- The mail-in function works as the service role, which is given nothing by
-- default here: the two email tables, and whose an address is.
grant select, insert, update, delete on public.school_mail to service_role;
grant select, update on public.school_inboxes to service_role;

-- The school an address belongs to, while it is on Premium
create function public.mail_school(p_address text) returns uuid
language sql stable security definer set search_path = '' as $$
  select i.school_id from public.school_inboxes i join public.schools s on s.id = i.school_id
  where i.address = p_address and s.plan = 'premium'
$$;
revoke all on function public.mail_school(text) from public, anon, authenticated;
grant execute on function public.mail_school(text) to service_role;
