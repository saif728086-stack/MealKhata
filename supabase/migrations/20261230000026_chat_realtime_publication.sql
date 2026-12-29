-- Chat realtime: publish mess_messages + reactions so the app
-- receives new messages/reactions instantly (no re-enter).
-- Idempotent; safe to run once approved.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'mess_messages'
  ) then
    alter publication supabase_realtime add table public.mess_messages;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'mess_message_reactions'
  ) then
    alter publication supabase_realtime
      add table public.mess_message_reactions;
  end if;
end $$;

-- Full old-record on delete so clients know which
-- message/reaction was removed.
alter table public.mess_messages replica identity full;
alter table public.mess_message_reactions replica identity full;
