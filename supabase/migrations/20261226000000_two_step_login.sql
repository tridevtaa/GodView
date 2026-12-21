-- Two-step login (an authenticator app code after Google sign-in).
--
-- Everything staff can do goes through current_email(). For someone who
-- has set up two-step login, it now answers only in a session that passed
-- the second step (aal2). A stolen Google sign-in alone gets nothing.
-- People without it set up are unchanged; the apps make owners and Godview
-- admins set it up (two_step_required).
--
-- Lost phone: delete the person's factor in the Supabase dashboard
-- (Authentication, Users, the person, Multi-factor), then they set it up again.

create or replace function public.current_email()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select lower(u.email)
  from auth.users u
  where u.id = auth.uid()
    and u.email_confirmed_at is not null
    and (
      coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
      or not exists (select 1 from auth.mfa_factors f where f.user_id = u.id and f.status = 'verified')
    )
$$;

-- Whether the signed-in person must set up two-step login first: owners of
-- any school and Godview admins, until they have.
create or replace function public.two_step_required()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from auth.users u
    where u.id = auth.uid()
      and u.email_confirmed_at is not null
      and not exists (select 1 from auth.mfa_factors f where f.user_id = u.id and f.status = 'verified')
      and (
        exists (select 1 from public.school_members m where lower(m.email) = lower(u.email) and m.role = 'owner')
        or exists (select 1 from public.godview_admins a where lower(a.email) = lower(u.email))
      )
  )
$$;
revoke execute on function public.two_step_required() from public, anon;
grant execute on function public.two_step_required() to authenticated;
