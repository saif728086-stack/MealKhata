-- Chat push/badge must never reach the sender
-- (Rayhan, 2026-12-31: নিজের পাঠানো chat message-এর
-- notification নিজেকে যাচ্ছে, unread badge-ও বাড়ছে).
--
-- PREPARE ONLY — do not run live without explicit approval.
--
-- Repo migration 00018 already defines this trigger
-- excluding the sender, but the live behaviour says the
-- live function differs (own message notifies self), so
-- re-assert the exact definition idempotently: one row
-- per OTHER active member, actor_id = sender, muted
-- members skipped. RLS (user_id is null or = auth.uid())
-- then keeps the sender from ever seeing a chat row for
-- their own message, so neither push nor badge can fire.
alter table public.profiles
  add column if not exists chat_notifications_muted
  boolean not null default false;

create or replace function public.notify_chat_message()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into mess_notifications(mess_id, user_id, kind, title, body, actor_id)
  select new.mess_id, mm.user_id, 'chat_message', 'মেস চ্যাট',
         left(new.body, 120), new.user_id
  from mess_members mm
  left join profiles p on p.id = mm.user_id
  where mm.mess_id = new.mess_id
    and mm.status = 'active'
    and mm.user_id <> new.user_id
    and coalesce(p.chat_notifications_muted, false) = false;
  return new;
exception when others then
  return new;
end $$;

drop trigger if exists mess_messages_chat_notify on public.mess_messages;
create trigger mess_messages_chat_notify
  after insert on public.mess_messages
  for each row execute function notify_chat_message();
