-- মিল আড্ডা — extra indexes for common lookups
-- 2026-12-28. NOT applied yet: Rayhan must approve first.
-- Idempotent: safe to run again. Existing indexes from earlier
-- migrations (mess_id+entry_date on entry tables, mess_members
-- user/mess, chat/duty/notice mess+date, expense_shares,
-- notifications, meal_requests mess+status) are not repeated.

-- Member lists and pending-request checks filter by mess + status.
create index if not exists mess_members_mess_status_idx
  on public.mess_members (mess_id, status);
create index if not exists mess_members_user_status_idx
  on public.mess_members (user_id, status);

-- Per-member monthly totals (dashboard_summary / member_balances).
create index if not exists meal_entries_user_date_idx
  on public.meal_entries (user_id, entry_date);
create index if not exists deposits_user_date_idx
  on public.deposits (user_id, entry_date);
create index if not exists bazar_entries_buyer_date_idx
  on public.bazar_entries (buyer_id, entry_date);

-- Offline-member claim / duplicate-email checks look up by email.
create index if not exists profiles_email_idx
  on public.profiles (lower(email))
  where email is not null;

-- "My meal requests" list.
create index if not exists meal_requests_user_date_idx
  on public.meal_requests (user_id, request_date desc);

-- mess_invites.code and accounting_months (mess_id, year, month)
-- already have unique constraints, so no extra index needed there.
