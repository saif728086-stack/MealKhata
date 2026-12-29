-- 1.0.8: entry notifications go ONLY to the person the entry
-- is about (Rayhan 2026-12-29: যার নামে যা হবে শুধু তার কাছে
-- notification যাবে), bazar duty delete always works for the
-- manager (completed/old included), and meals can be added
-- only once per member per date.
--
-- Before this, notify_entry_insert() inserted user_id = null,
-- which send-push treats as broadcast to every member except
-- the actor. Now user_id = subject:
--   meal    -> meal_entries.user_id
--   deposit -> deposits.user_id
--   bazar   -> bazar_entries.buyer_id (null buyer: no row)
--   expense -> created_by here; expense_shares trigger below
--              notifies each share member (except creator).
-- If the subject is the actor themselves the row is still
-- written (it is their own feed entry); send-push pushes to
-- row.user_id only, so nobody else's phone rings.
--
-- Idempotent: safe to re-run. The meal unique index creation
-- will fail if duplicate (mess, member, date) meal rows
-- already exist; check first with:
--   select mess_id, user_id, entry_date, count(*)
--   from public.meal_entries
--   group by 1, 2, 3 having count(*) > 1;
-- and merge duplicates by hand (accounting rows are never
-- deleted here). Markers: notify_entry_insert /
-- notify_expense_share_insert / meal_entries_once_per_day /
-- bazar_duties: delete by manager

-- 1. Entry trigger: subject-only recipient.
create or replace function public.notify_entry_insert()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_kind text;
  v_title text;
  v_body text;
  v_subject uuid;
  v_date text := public.bangla_date_text(new.entry_date);
begin
  if tg_table_name = 'meal_entries' then
    v_kind := 'meal';
    v_subject := new.user_id;
    v_title := '🍔🍛 মিল যুক্ত করা হয়েছে';
    v_body := 'আপনার নামে ' ||
      public.notification_amount_text(new.quantity) ||
      ' মিল যুক্ত করা হয়েছে (' || v_date || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' নোট: ' || trim(new.note) else '' end;
  elsif tg_table_name = 'bazar_entries' then
    v_kind := 'bazar';
    v_subject := new.buyer_id;
    v_title := '🛒 বাজার খরচ যুক্ত করা হয়েছে';
    v_body := 'আপনার বাজারে ' ||
      public.notification_amount_text(new.amount) ||
      ' টাকা খরচ যুক্ত করা হয়েছে (' || v_date || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' বিবরণ: ' || trim(new.note) else '' end;
  elsif tg_table_name = 'deposits' then
    v_kind := 'deposit';
    v_subject := new.user_id;
    v_title := '💰 টাকা জমা করা হয়েছে';
    v_body := 'আপনার নামে ' ||
      public.notification_amount_text(new.amount) ||
      ' টাকা জমা করা হয়েছে (' || v_date || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' নোট: ' || trim(new.note) else '' end;
  elsif tg_table_name = 'expenses' then
    v_kind := 'expense';
    v_subject := new.created_by;
    v_title := '🧾 অন্যান্য খরচ যুক্ত করা হয়েছে';
    v_body := 'আপনার নামে ' || new.category || ' খাতে ' ||
      public.notification_amount_text(new.amount) ||
      ' টাকা খরচ যুক্ত করা হয়েছে (' || v_date || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' নোট: ' || trim(new.note) else '' end;
  else
    return new;
  end if;

  if v_subject is null then
    return new;
  end if;

  insert into public.mess_notifications
    (mess_id, user_id, actor_id, type, kind, title, body)
  values
    (new.mess_id, v_subject, new.created_by, v_kind, v_kind,
     v_title, v_body);
  return new;
end;
$$;

-- 2. Expense shares: each member the expense is split with
-- gets their own notification (creator already got one from
-- the expenses trigger above).
create or replace function public.notify_expense_share_insert()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_expense public.expenses;
begin
  select * into v_expense
  from public.expenses where id = new.expense_id;
  if not found or new.user_id = v_expense.created_by then
    return new;
  end if;
  insert into public.mess_notifications
    (mess_id, user_id, actor_id, type, kind, title, body)
  values
    (v_expense.mess_id, new.user_id, v_expense.created_by,
     'expense', 'expense', '🧾 অন্যান্য খরচ যুক্ত করা হয়েছে',
     'আপনার নামে ' || v_expense.category || ' খাতে ' ||
       public.notification_amount_text(v_expense.amount) ||
       ' টাকা খরচ যুক্ত করা হয়েছে (' ||
       public.bangla_date_text(v_expense.entry_date) || ')।' ||
       case when v_expense.note is not null
                 and trim(v_expense.note) <> ''
            then ' নোট: ' || trim(v_expense.note) else '' end);
  return new;
end;
$$;

drop trigger if exists expense_shares_notify_insert
  on public.expense_shares;
create trigger expense_shares_notify_insert
  after insert on public.expense_shares
  for each row execute function public.notify_expense_share_insert();

-- 3. Bazar duty delete: explicit manager delete policy so
-- completed/old duties can always be removed by the manager
-- (the auto bazar entry keeps existing; its bazar_duty_id
-- is set null by the FK from 00016). The broad
-- "write by manager" policy stays for insert/update.
drop policy if exists "bazar_duties: delete by manager"
  on public.bazar_duties;
create policy "bazar_duties: delete by manager"
  on public.bazar_duties
  for delete
  using (public.mess_role_of(mess_id) = 'manager');

-- 4. Meal once per member per date (server guarantee; the
-- app also checks and shows a clear message).
create unique index if not exists meal_entries_once_per_day
  on public.meal_entries (mess_id, user_id, entry_date);

notify pgrst, 'reload schema';
