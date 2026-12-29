-- 00023: meal once-per-day per period, manager duty delete RPC,
-- bazar leftover money. DO NOT auto-run; needs explicit approval.
--
-- 1. Meal once per member per date PER accounting period.
--    00019 indexed (mess_id, user_id, entry_date) globally, so a
--    new period reusing the same calendar date was blocked by
--    the previous period's meal (user report 2026-12-29).
--    period_id is stamped by the 00013 guard trigger on insert.
--    Rows with null period_id (pre-00013 leftovers) keep a
--    date-only unique guard via the partial index below.
drop index if exists public.meal_entries_once_per_day;
create unique index meal_entries_once_per_day
  on public.meal_entries (mess_id, user_id, entry_date, period_id)
  where period_id is not null;
create unique index if not exists meal_entries_once_per_day_no_period
  on public.meal_entries (mess_id, user_id, entry_date)
  where period_id is null;

-- 2. Bazar duty delete for managers. The 00019 delete policy
--    exists on paper but delete still failed for the manager on
--    device (foreign-schema leftovers in this project have
--    bitten before). A security-definer RPC checks the manager
--    role itself, unlinks the auto bazar entry (kept, per 00019
--    behaviour), then deletes. Returns false when not allowed /
--    not found instead of raising, so the app can show a plain
--    message. App falls back to direct delete pre-migration.
create or replace function public.delete_bazar_duty(p_duty_id uuid)
returns boolean
language plpgsql security definer set search_path = public
as $$
declare
  v_mess_id uuid;
begin
  select mess_id into v_mess_id
    from public.bazar_duties where id = p_duty_id;
  if v_mess_id is null then
    return false;
  end if;
  if public.mess_role_of(v_mess_id) is distinct from 'manager' then
    return false;
  end if;
  update public.bazar_entries
     set bazar_duty_id = null
   where bazar_duty_id = p_duty_id;
  delete from public.bazar_duties where id = p_duty_id;
  return true;
end;
$$;
grant execute on function public.delete_bazar_duty(uuid)
  to authenticated;

-- 3. Bazar leftover money (বেঁচে যাওয়া টাকা). Assignee reports
--    it at বাজার হয়েছে confirm; on manager approve only
--    bazar_amount - leftover_amount is added as bazar expense,
--    so the leftover stays in the mess balance (no separate
--    deposit row, no double counting).
alter table public.bazar_duties
  add column if not exists leftover_amount numeric(12,2);
alter table public.bazar_duties
  drop constraint if exists bazar_duties_leftover_check;
alter table public.bazar_duties
  add constraint bazar_duties_leftover_check
  check (leftover_amount is null
         or (leftover_amount >= 0
             and leftover_amount <= coalesce(bazar_amount, 0)));

-- Auto-entry trigger: net amount instead of gross. Same
-- once-only marker/conflict behaviour as 00016. If the whole
-- amount is leftover, no entry is added.
create or replace function public.add_bazar_entry_on_duty_completed()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_marker text :=
    'বাজার ডিউটি থেকে যোগ হয়েছে [bazar-duty:' || new.id || ']';
  v_net numeric := coalesce(new.bazar_amount, 0)
                   - coalesce(new.leftover_amount, 0);
begin
  if new.status = 'completed'
     and old.status is distinct from 'completed'
     and v_net > 0 then
    insert into public.bazar_entries
      (mess_id, buyer_id, entry_date, amount, note,
       created_by, bazar_duty_id)
    select new.mess_id, new.user_id, new.duty_date,
           v_net, v_marker,
           coalesce(auth.uid(), new.decided_by, new.user_id),
           new.id
     where not exists (
       select 1 from public.bazar_entries e
        where e.mess_id = new.mess_id
          and e.note = v_marker
     )
    on conflict (bazar_duty_id) where bazar_duty_id is not null
    do nothing;
  end if;
  return new;
end;
$$;

-- 4. Shared expense notification: show the per-person share,
--    not the full amount to everyone (500 split by 5 showed
--    500 to each). Accounting already splits correctly
--    (expense_share_for: amount / share_count, verified).
--    Statement-level trigger so the total share count is known
--    (app inserts all share rows in one statement).
create or replace function public.notify_expense_shares_insert()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into public.mess_notifications
    (mess_id, user_id, actor_id, type, kind, title, body)
  select e.mess_id, s.user_id, e.created_by,
         'expense', 'expense',
         '🧾 অন্যান্য খরচ যুক্ত করা হয়েছে',
         'আপনার ভাগে ' || e.category || ' খাতে ' ||
           public.notification_amount_text(
             e.amount / nullif(c.share_count, 0)) ||
           ' টাকা খরচ যুক্ত করা হয়েছে (মোট ' ||
           public.notification_amount_text(e.amount) ||
           ' টাকা, ' || c.share_count || ' জনে ভাগ, ' ||
           public.bangla_date_text(e.entry_date) || ')।' ||
           case when e.note is not null and trim(e.note) <> ''
                then ' নোট: ' || trim(e.note) else '' end
    from new_shares s
    join public.expenses e on e.id = s.expense_id
    join lateral (
      select count(*) as share_count
        from public.expense_shares x
       where x.expense_id = s.expense_id
    ) c on true
   where s.user_id <> e.created_by;
  return null;
end;
$$;
drop trigger if exists expense_shares_notify_insert
  on public.expense_shares;
create trigger expense_shares_notify_insert
  after insert on public.expense_shares
  referencing new table as new_shares
  for each statement
  execute function public.notify_expense_shares_insert();

notify pgrst, 'reload schema';
