-- মিল আড্ডা: chat reactions + reply (Messenger-style).
--
-- Long-press a message to react with one emoji per member
-- (tap the same emoji again to remove it) and swipe/tap
-- Reply to quote the original message.
--
-- Idempotent: safe to re-run.
-- Markers: mess_messages_reply_to_id /
-- mess_message_reactions / guard_reply_same_mess

-- 1. Reply link on the message itself.
alter table public.mess_messages
  add column if not exists reply_to_id uuid
  references public.mess_messages(id) on delete set null;

create index if not exists mess_messages_reply_to_idx
  on public.mess_messages (reply_to_id)
  where reply_to_id is not null;

-- A reply may only quote a message from the same mess.
create or replace function public.guard_reply_same_mess()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.reply_to_id is not null and not exists (
    select 1 from public.mess_messages
    where id = new.reply_to_id and mess_id = new.mess_id
  ) then
    raise exception 'reply_not_in_mess';
  end if;
  return new;
end;
$$;

drop trigger if exists mess_messages_reply_guard
  on public.mess_messages;
create trigger mess_messages_reply_guard
  before insert or update of reply_to_id
  on public.mess_messages
  for each row execute function public.guard_reply_same_mess();

-- 2. One reaction per member per message.
create table if not exists public.mess_message_reactions (
  message_id uuid not null
    references public.mess_messages(id) on delete cascade,
  mess_id uuid not null
    references public.messes(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 8),
  created_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

create index if not exists mess_message_reactions_mess_idx
  on public.mess_message_reactions (mess_id, message_id);

alter table public.mess_message_reactions enable row level security;

drop policy if exists "mess_message_reactions: read by member"
  on public.mess_message_reactions;
create policy "mess_message_reactions: read by member"
  on public.mess_message_reactions
  for select using (public.is_mess_member(mess_id));

drop policy if exists "mess_message_reactions: write own"
  on public.mess_message_reactions;
create policy "mess_message_reactions: write own"
  on public.mess_message_reactions
  for all
  using (
    public.is_mess_member(mess_id) and user_id = auth.uid()
  )
  with check (
    public.is_mess_member(mess_id) and user_id = auth.uid()
  );

notify pgrst, 'reload schema';
