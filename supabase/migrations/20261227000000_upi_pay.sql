-- Parents pay fees by UPI straight to the school's own UPI ID: no gateway,
-- no fee, and Godview never holds the money. The parent's UPI app opens
-- with the school's ID, the amount and a note filled in; after paying they
-- give the 12-digit UTR (the UPI reference). Someone with fees edit access
-- checks it against the bank and confirms, which records the payment and
-- its receipt as at the counter (record_payment), or turns it down.

-- The school's UPI ID and the name on it. Owners set them (only owners can
-- update a school row, "owner edits school profile"); parents read them
-- with the school row.
alter table public.schools
  add column upi_id text check (upi_id ~ '^[A-Za-z0-9._-]{2,128}@[A-Za-z][A-Za-z0-9.-]{1,64}$'),
  add column upi_name text check (char_length(upi_name) between 1 and 60);

grant update (upi_id, upi_name) on public.schools to authenticated;

create table public.upi_claims (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools (id) on delete cascade,
  student_id uuid not null references public.students (id) on delete cascade,
  amount numeric(12, 2) not null check (amount > 0 and amount <= 1000000),
  utr text not null check (utr ~ '^[0-9]{12}$'),
  paid_on date not null default current_date,
  phone text not null,
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected')),
  reason text,
  payment_id uuid references public.fee_payments (id) on delete set null,
  decided_by text,
  decided_at timestamptz,
  created_at timestamptz not null default now(),
  -- One UTR is one payment
  unique (school_id, utr)
);

create index upi_claims_pending on public.upi_claims (school_id) where status = 'pending';
create index upi_claims_student on public.upi_claims (student_id, created_at desc);

alter table public.upi_claims enable row level security;

-- Parents see their own children's; the fees team sees the school's.
-- Nobody writes directly: the functions below do.
create policy "parents read their children's upi claims" on public.upi_claims
  for select to authenticated using (public.is_parent_of(student_id));
create policy "fees team reads upi claims" on public.upi_claims
  for select to authenticated using (public.can_wide(school_id, 'fees', 1));

grant select on public.upi_claims to authenticated;

-- A parent: "I paid this much by UPI, here is the UTR".
create or replace function public.claim_upi_payment(p_student uuid, p_amount numeric, p_utr text, p_paid_on date default null)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
  s public.students;
  sch public.schools;
  ref text := regexp_replace(coalesce(p_utr, ''), '\s', '', 'g');
  day date := coalesce(p_paid_on, current_date);
  cid uuid;
begin
  select * into s from public.students where id = p_student;
  if s.id is null or not public.is_parent_of(p_student) then
    raise exception 'not allowed';
  end if;
  select * into sch from public.schools where id = s.school_id;
  if sch.upi_id is null then
    raise exception 'no-upi';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 1000000 then
    raise exception 'amount';
  end if;
  if ref !~ '^[0-9]{12}$' then
    raise exception 'utr';
  end if;
  if day > current_date or day < current_date - 30 then
    raise exception 'date';
  end if;
  -- Already given, or already on a receipt at this school
  if exists (select 1 from public.upi_claims where school_id = s.school_id and utr = ref)
     or exists (select 1 from public.fee_payments where school_id = s.school_id and reference = ref and status <> 'cancelled') then
    raise exception 'utr-used';
  end if;
  -- A few waiting at a time is plenty
  if (select count(*) from public.upi_claims where student_id = p_student and status = 'pending') >= 5 then
    raise exception 'too-many';
  end if;
  insert into public.upi_claims (school_id, student_id, amount, utr, paid_on, phone)
  values (s.school_id, p_student, round(p_amount, 2), ref, day, public.current_phone())
  returning id into cid;
  return cid;
end
$$;

-- The fees team: the money is in the bank, so record it (a receipt, the
-- dues it pays, oldest first).
create or replace function public.confirm_upi_claim(p_claim uuid, p_collected_by text, p_device jsonb default null)
returns table (payment_id uuid, receipt_no text)
language plpgsql
security definer
set search_path to ''
as $$
declare
  c public.upi_claims;
  paid record;
begin
  select * into c from public.upi_claims where id = p_claim for update;
  if c.id is null or not public.can_wide(c.school_id, 'fees', 2) then
    raise exception 'not allowed';
  end if;
  if c.status <> 'pending' then
    raise exception 'already-decided';
  end if;
  select * into paid from public.record_payment(c.student_id, c.amount, 'upi', c.utr, c.paid_on,
    'Paid by UPI to the school, confirmed from the UTR', p_collected_by, p_device, null);
  update public.upi_claims
  set status = 'confirmed', payment_id = paid.payment_id, decided_by = public.current_email(), decided_at = now()
  where id = c.id;
  return query select paid.payment_id, paid.receipt_no;
end
$$;

-- The fees team: not in the bank (or the wrong amount); the parent sees why.
create or replace function public.reject_upi_claim(p_claim uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path to ''
as $$
declare
  c public.upi_claims;
begin
  select * into c from public.upi_claims where id = p_claim for update;
  if c.id is null or not public.can_wide(c.school_id, 'fees', 2) then
    raise exception 'not allowed';
  end if;
  if c.status <> 'pending' then
    raise exception 'already-decided';
  end if;
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'reason';
  end if;
  update public.upi_claims
  set status = 'rejected', reason = left(trim(p_reason), 200), decided_by = public.current_email(), decided_at = now()
  where id = c.id;
end
$$;

revoke all on function public.claim_upi_payment(uuid, numeric, text, date) from public, anon;
revoke all on function public.confirm_upi_claim(uuid, text, jsonb) from public, anon;
revoke all on function public.reject_upi_claim(uuid, text) from public, anon;
grant execute on function public.claim_upi_payment(uuid, numeric, text, date) to authenticated;
grant execute on function public.confirm_upi_claim(uuid, text, jsonb) to authenticated;
grant execute on function public.reject_upi_claim(uuid, text) to authenticated;
