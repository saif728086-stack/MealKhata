-- মিল আড্ডা: bazar duty amount (টাকা নিয়ে যাবে) + auto entry.
--
-- The manager may set bazar_duties.bazar_amount when assigning
-- a duty. When the manager approves the assignee's
-- `বাজার হয়েছে` request (status -> completed), that amount is
-- added ONCE as a bazar_entries row for the assignee
-- (buyer_id = assignee, entry_date = duty_date).
--
-- The app already does this client-side with a note marker
-- (`বাজার ডিউটি থেকে যোগ হয়েছে [bazar-duty:<duty id>]`) and an
-- existing-entry check, so the feature works before this
-- migration. What only the server can guarantee is atomicity:
-- without this trigger, an approval that succeeds while the
-- entry insert fails (app killed, network drop) leaves a
-- completed duty with no entry. With it, the entry insert runs
-- inside the approval update's transaction — both land or
-- neither does (e.g. no open period rolls the approval back
-- and the duty stays confirm_requested for a retry).
--
-- Once-only is enforced three ways: the trigger only fires on
-- the transition into completed, it skips when a marker-note
-- entry already exists, and a partial unique index on
-- bazar_entries.bazar_duty_id rejects any second entry for the
-- same duty (the app treats that conflict as "already added").
--
-- Idempotent: safe to re-run. If duplicate marker entries were
-- somehow created before this migration, the unique index
-- creation will fail and stop the migration — check with:
--   select bazar_duty_id, count(*) from public.bazar_entries
--   where bazar_duty_id is not null
--   group by 1 having count(*) > 1;
-- (after the backfill below) and remove the duplicate entry
-- rows by hand; accounting rows are never deleted here.
-- Markers: bazar_duties_bazar_amount_check /
-- bazar_entries_bazar_duty_id_key /
-- add_bazar_entry_on_duty_completed / বাজার ডিউটি থেকে যোগ হয়েছে

-- 1. Amount column (already live per app work; no-op there).
alter table public.bazar_duties
  add column if not exists bazar_amount numeric(12,2);
alter table public.bazar_duties
  drop constraint if exists bazar_duties_bazar_amount_check;
alter table public.bazar_duties
  add constraint bazar_duties_bazar_amount_check
  check (bazar_amount is null or bazar_amount >= 0);

-- 2. Link from the auto entry back to its duty + once-only.
alter table public.bazar_entries
  add column if not exists bazar_duty_id uuid
  references public.bazar_duties(id) on delete set null;

-- Backfill entries the app added before this migration,
-- recognised by their note marker.
update public.bazar_entries e
   set bazar_duty_id = d.id
  from public.bazar_duties d
 where e.bazar_duty_id is null
   and e.note =
       'বাজার ডিউটি থেকে যোগ হয়েছে [bazar-duty:' || d.id || ']';

create unique index if not exists bazar_entries_bazar_duty_id_key
  on public.bazar_entries (bazar_duty_id)
  where bazar_duty_id is not null;

-- 3. Freeze bazar_amount (and note) for non-managers.
-- Replaces guard_bazar_duty_confirm from 00015: previously an
-- assignee could change note/bazar_amount in the same update
-- that requests confirmation (or in a same-status update),
-- inflating the amount the manager later approves into the
-- accounts. Managers may still edit the amount before deciding.
create or replace function public.guard_bazar_duty_confirm()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_is_manager boolean :=
    public.mess_role_of(old.mess_id) = 'manager';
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

-- 4. Auto bazar entry on approval, same transaction.
-- The entry insert fires the existing period guard (stamps the
-- open period; raises no_open_period, rolling the approval
-- back) and the entry notification trigger, exactly like a
-- manually added bazar entry.
create or replace function public.add_bazar_entry_on_duty_completed()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_marker text :=
    'বাজার ডিউটি থেকে যোগ হয়েছে [bazar-duty:' || new.id || ']';
begin
  if new.status = 'completed'
     and old.status is distinct from 'completed'
     and coalesce(new.bazar_amount, 0) > 0 then
    insert into public.bazar_entries
      (mess_id, buyer_id, entry_date, amount, note,
       created_by, bazar_duty_id)
    select new.mess_id, new.user_id, new.duty_date,
           new.bazar_amount, v_marker,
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

drop trigger if exists bazar_duties_add_entry_on_completed
  on public.bazar_duties;
create trigger bazar_duties_add_entry_on_completed
  after update of status on public.bazar_duties
  for each row execute function public.add_bazar_entry_on_duty_completed();

notify pgrst, 'reload schema';
