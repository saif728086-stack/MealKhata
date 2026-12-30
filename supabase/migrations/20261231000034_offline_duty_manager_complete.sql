-- Phone-less (offline) member's bazar duty: manager
-- completes it directly (Rayhan, 2026-12-31).
--
-- PREPARE ONLY — do not run live without explicit approval.
--
-- Today the guard (00016) allows only:
--   pending_duty/rejected -> confirm_requested (assignee)
--   confirm_requested -> completed/rejected (manager)
-- A phone-less assignee can never make the first move, so
-- their duty sits pending forever. Add one transition:
--   pending_duty/rejected -> completed, manager only, and
--   only when the assignee's profile is_offline.
-- Everything else in the guard is unchanged from 00016.
-- The completed auto-entry trigger (00016, net of
-- leftover since 00023) fires on this transition exactly
-- like an approval, so the amount lands once as a bazar
-- entry for the offline member.
create or replace function public.guard_bazar_duty_confirm()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_is_manager boolean :=
    public.mess_role_of(old.mess_id) = 'manager';
  v_assignee_offline boolean;
begin
  if tg_op = 'INSERT' then
    new.status := 'pending_duty';
    new.confirm_requested_at := null;
    new.decided_at := null;
    new.decided_by := null;
    return new;
  end if;
  -- Offline-member claim: the row is handed to the claimer
  -- unchanged apart from user_id.
  if new.user_id = auth.uid() and old.user_id <> new.user_id
     and new.mess_id = old.mess_id
     and new.duty_date = old.duty_date
     and new.status = old.status
     and new.note is not distinct from old.note
     and new.bazar_amount is not distinct from old.bazar_amount then
    return new;
  end if;
  if new.status is distinct from old.status then
    if new.mess_id <> old.mess_id
       or new.user_id <> old.user_id
       or new.duty_date <> old.duty_date then
      raise exception 'bazar_duty_transition';
    end if;
    if not v_is_manager
       and (new.note is distinct from old.note
            or new.bazar_amount is distinct from old.bazar_amount) then
      raise exception 'bazar_duty_transition';
    end if;
    if old.status in ('pending_duty', 'rejected')
       and new.status = 'confirm_requested' then
      if auth.uid() <> old.user_id then
        raise exception 'bazar_duty_transition';
      end if;
      new.confirm_requested_at := now();
      new.decided_at := null;
      new.decided_by := null;
    elsif old.status in ('pending_duty', 'rejected')
          and new.status = 'completed' then
      -- Manager completing for a phone-less member who
      -- cannot request confirmation themselves.
      select coalesce(p.is_offline, false) into v_assignee_offline
        from public.profiles p
       where p.id = old.user_id;
      if not v_is_manager or not coalesce(v_assignee_offline, false) then
        raise exception 'bazar_duty_transition';
      end if;
      new.decided_at := now();
      new.decided_by := auth.uid();
    elsif old.status = 'confirm_requested'
          and new.status in ('completed', 'rejected') then
      if not v_is_manager then
        raise exception 'bazar_duty_transition';
      end if;
      new.decided_at := now();
      new.decided_by := auth.uid();
    else
      raise exception 'bazar_duty_transition';
    end if;
  else
    if not v_is_manager
       and (new.mess_id <> old.mess_id
            or new.user_id <> old.user_id
            or new.duty_date <> old.duty_date
            or new.note is distinct from old.note
            or new.bazar_amount is distinct from old.bazar_amount) then
      raise exception 'bazar_duty_transition';
    end if;
    new.confirm_requested_at := old.confirm_requested_at;
    new.decided_at := old.decided_at;
    new.decided_by := old.decided_by;
  end if;
  return new;
end;
$$;

drop trigger if exists bazar_duties_confirm_guard
  on public.bazar_duties;
create trigger bazar_duties_confirm_guard
  before insert or update on public.bazar_duties
  for each row execute function public.guard_bazar_duty_confirm();
