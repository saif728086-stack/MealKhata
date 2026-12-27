-- মিল আড্ডা — fix live mess_notifications shape
-- Live table predates migration 00007: type is NOT NULL with no
-- default and user_id is NOT NULL, so notification inserts from
-- join_mess / approve_member / entry triggers fail.
-- Markers: notifications_fix / type default / user_id drop not null
alter table public.mess_notifications
  alter column type set default 'notice';
alter table public.mess_notifications
  alter column user_id drop not null;
