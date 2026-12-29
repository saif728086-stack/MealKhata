-- 00024: record of ad-hoc fixes ALREADY LIVE (run directly on
-- 2026-12-29 evening after user reports; this file exists so
-- the schema is reproducible). Every statement is idempotent,
-- so re-running it is a no-op. Still needs explicit approval
-- before anyone runs it.
--
-- 1. Notification FK drop. mess_notifications.actor_id /
--    user_id pointed at auth.users, but offline (phone-less)
--    members have no auth.users row, so adding one failed with
--    a foreign-key error when the join notification was
--    inserted. Notifications reference mess members, who may
--    be offline profiles, so the auth FKs go.
alter table public.mess_notifications
  drop constraint if exists mess_notifications_actor_id_fkey;
alter table public.mess_notifications
  drop constraint if exists mess_notifications_user_id_fkey;

-- 2. No "X মেসে যোগ দিয়েছেন" notification. A leftover
--    mess_members_notify trigger announced every join to the
--    whole mess; the user said nobody needs to know that.
--    Join requests still notify managers through the app's
--    own flow.
drop trigger if exists mess_members_notify on public.mess_members;

-- 3. Notice notifications carry title AND body. The old
--    mess_notices trigger executed the foreign
--    notify_entry_insert(), which reads new.entry_date and
--    threw on every notice insert, so notices could not be
--    posted at all. Replaced with a dedicated function that
--    notifies every other active member; the body is the
--    notice title, then the notice text on the next line
--    (title alone was not enough). Notification failure must
--    never block the notice itself, hence the exception guard.
create or replace function public.notify_notice_insert()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  begin
    insert into public.mess_notifications
      (mess_id, user_id, actor_id, type, title, body, kind)
    select
      new.mess_id,
      m.user_id,
      new.created_by,
      'notice',
      '📢 নতুন নোটিশ',
      coalesce(new.title, '') ||
        case
          when new.body is not null and trim(new.body) <> ''
            then E'\n' || new.body
          else ''
        end,
      'notice'
    from public.mess_members m
    where m.mess_id = new.mess_id
      and m.status = 'active'
      and m.user_id is distinct from new.created_by;
  exception when others then
    null;
  end;
  return new;
end;
$$;

drop trigger if exists mess_notices_notify_insert on public.mess_notices;
create trigger mess_notices_notify_insert
  after insert on public.mess_notices
  for each row execute function public.notify_notice_insert();
