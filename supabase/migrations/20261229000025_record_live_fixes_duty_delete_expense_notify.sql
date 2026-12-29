-- 00025: record 2026-12-29 ad-hoc live fixes + duty delete
-- in a closed month + expense creator gets no own notification.
-- Idempotent; safe to run over the already-live state.

-- 1. mess_role_of (created live 2026-12-29; policies and
--    delete_bazar_duty depend on it).
create or replace function public.mess_role_of(p_mess_id uuid)
returns text language sql security definer set search_path = public
as $$
  select role from public.mess_members
   where mess_id = p_mess_id and user_id = auth.uid()
     and status = 'active' limit 1
$$;
grant execute on function public.mess_role_of(uuid) to authenticated;

-- 2. Manager delete policy (added live 2026-12-29).
drop policy if exists bazar_duties_delete_manager
  on public.bazar_duties;
create policy bazar_duties_delete_manager
  on public.bazar_duties for delete to authenticated
  using (exists (
    select 1 from public.mess_members m
     where m.mess_id = bazar_duties.mess_id
       and m.user_id = auth.uid()
       and m.role = 'manager' and m.status = 'active'));

-- 3. Duty insert notification must never block assigning
--    (exception-guarded version put live 2026-12-29).
create or replace function public.notify_bazar_duty_insert()
returns trigger language plpgsql security definer
set search_path = public as $$
begin
  begin
    insert into public.mess_notifications
      (mess_id, user_id, actor_id, type, title, body, kind)
    values (new.mess_id, new.user_id, new.created_by,
      'bazar_duty', '🛒 বাজার ডিউটি',
      'আপনার বাজার ডিউটি দেওয়া হয়েছে (' || new.duty_date || ')।',
      'bazar_duty');
  exception when others then null;
  end;
  return new;
end $$;

-- 4. Closed-month duty delete: unlinking the auto bazar entry
--    (bazar_duty_id -> null, incl. the FK ON DELETE SET NULL)
--    is not an accounting change, so guard_entry_period must
--    allow an update that changes only bazar_duty_id.
--    Verified live 2026-12-29: delete raised month_closed
--    from the unlink update.
create or replace function public.guard_entry_period()
returns trigger language plpgsql security definer
set search_path = public as $$
declare
  v_period public.accounting_periods;
begin
  if tg_op = 'INSERT' then
    select * into v_period from public.accounting_periods
     where mess_id = new.mess_id and status = 'open';
    if not found then
      raise exception 'no_open_period';
    end if;
    new.period_id := v_period.id;
    if tg_table_name = 'meal_entries' and not exists (
      select 1 from public.bazar_entries
       where mess_id = new.mess_id and period_id = v_period.id
    ) then
      raise exception 'bazar_first';
    end if;
    return new;
  end if;
  if tg_op = 'UPDATE' and tg_table_name = 'bazar_entries'
     and (to_jsonb(old) - 'bazar_duty_id')
         = (to_jsonb(new) - 'bazar_duty_id') then
    return new;
  end if;
  if old.period_id is not null and exists (
    select 1 from public.accounting_periods
     where id = old.period_id and status = 'closed'
  ) then
    raise exception 'month_closed';
  end if;
  return coalesce(new, old);
end $$;

-- delete_bazar_duty: no manual unlink (FK SET NULL does it,
-- now allowed by the guard above).
create or replace function public.delete_bazar_duty(p_duty_id uuid)
returns boolean language plpgsql security definer
set search_path = public as $$
declare v_mess uuid;
begin
  select mess_id into v_mess
    from public.bazar_duties where id = p_duty_id;
  if v_mess is null then return false; end if;
  if not exists (
    select 1 from public.mess_members
     where mess_id = v_mess and user_id = auth.uid()
       and role = 'manager' and status = 'active') then
    return false;
  end if;
  delete from public.bazar_duties where id = p_duty_id;
  return true;
end $$;
grant execute on function public.delete_bazar_duty(uuid)
  to authenticated;

-- 5. Expense notification only to subject/share members:
--    the creator must NOT get a notification for an expense
--    they added for someone else. Share rows already notify
--    each share member except the creator (00023), so the
--    expenses branch of notify_entry_insert now inserts
--    nothing. Other entry kinds unchanged from 00019.
create or replace function public.notify_entry_insert()
returns trigger language plpgsql security definer
set search_path = public as $$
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
    -- Share trigger notifies subject/share members only.
    return new;
  else
    return new;
  end if;
  if v_subject is null or v_subject = new.created_by then
    return new;
  end if;
  insert into public.mess_notifications
    (mess_id, user_id, actor_id, type, kind, title, body)
  values
    (new.mess_id, v_subject, new.created_by, v_kind, v_kind,
     v_title, v_body);
  return new;
end $$;

notify pgrst, 'reload schema';
