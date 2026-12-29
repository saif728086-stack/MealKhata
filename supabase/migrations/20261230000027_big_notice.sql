-- Big notices (e.g. a full privacy policy paste) failed:
-- mess_notices.body was capped at 2000 chars. Raise to
-- 20000 and truncate the notification body so the push
-- payload stays small; full text lives on the notice board.
alter table public.mess_notices
  drop constraint if exists mess_notices_body_check;
alter table public.mess_notices
  add constraint mess_notices_body_check
  check (char_length(trim(body)) between 1 and 20000);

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
      left(
        coalesce(new.title, '') ||
          case
            when new.body is not null and trim(new.body) <> ''
              then E'\n' || new.body
            else ''
          end,
        240
      ) || case
             when char_length(coalesce(new.title, '') ||
                    coalesce(new.body, '')) > 239
             then '…'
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
