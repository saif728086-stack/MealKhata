-- Record of the live fix applied 2026-12-30: chat message
-- notifications never arrived because the kind check on
-- mess_notifications did not allow 'chat_message', so every
-- chat notify insert failed the constraint. The live database
-- already has this; running it again is a no-op in effect
-- (drop + re-add the same constraint).

alter table public.mess_notifications
  drop constraint if exists mess_notifications_kind_check;

alter table public.mess_notifications
  add constraint mess_notifications_kind_check
  check (kind in ('meal', 'bazar', 'deposit', 'expense', 'notice',
                  'join_request', 'join_approved',
                  'meal_request', 'meal_request_decided', 'bazar_duty',
                  'permission',
                  'month_closed', 'month_started',
                  'chat_message'));
