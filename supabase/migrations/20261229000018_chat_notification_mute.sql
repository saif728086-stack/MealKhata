-- Chat notification mute (1.0.7). Prepare only; run with
-- explicit approval. Idempotent.
-- profiles.chat_notifications_muted: app profile toggle
-- syncs here; send-push skips chat_message for muted users,
-- and the chat notify trigger stops creating rows for them.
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
