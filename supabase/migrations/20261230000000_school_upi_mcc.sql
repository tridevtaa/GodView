-- Optional bank-assigned merchant category for the school's UPI address.
-- The existing school owner update policy applies to this column as well.
alter table public.schools add column upi_mcc text
  check (upi_mcc is null or (upi_id is not null and upi_mcc ~ '^[0-9]{4}$' and upi_mcc <> '0000'));
grant update (upi_mcc) on public.schools to authenticated;
