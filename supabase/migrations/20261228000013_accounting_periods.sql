-- মিল আড্ডা — accounting periods (মাস বন্ধ / নতুন মাস শুরু)
-- 2026-12-28, Rayhan's order: no calendar rule. The manager can
-- close the month (period) on any day; every member gets a
-- notification; a new period starts with the same members.
-- Also: meal-request re-send after a decision, and the
-- bazar-before-meal rule enforced server-side.
-- Idempotent: safe to re-run.
--
-- Markers for verification before Run:
--   accounting_periods / close_current_period / start_new_period
--   / month_closed / bazar_first / meal_requests_pending_unique
--
-- NOTE: needs Rayhan's approval before running (standing rule).
--
-- Live-DB revision 2026-12-28 (first run failed, nothing applied):
-- the live DB still carries foreign objects from the wrong-schema
-- era -- dashboard_summary/member_balances returning TABLE over
-- old meals/members/months tables, no expense_share_for, and
-- locked_guard triggers whose prevent_locked_month_write() reads
-- old.year/old.month (columns that do not exist on the entry
-- tables; that is what raised 'entry_date does not exist' class
-- errors during writes/backfill). Section 0 removes those first,
-- before any backfill, so no stale guard can fire mid-migration.

-- 0. Remove stale foreign objects (idempotent).
-- 0a. Every trigger on the entry tables that runs the old
-- prevent_locked_month_write(), whatever its name, plus the
-- known names explicitly, plus this migration's own period
-- guards (re-created in section 5) so the section-3 backfill
-- UPDATE can never trip a guard on a re-run.
do $$
declare r record;
begin
  for r in
    select t.tgname, c.relname as tbl
    from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    join pg_namespace n on n.oid = c.relnamespace
    join pg_proc p on p.oid = t.tgfoid
    where n.nspname = 'public'
      and c.relname in ('meal_entries','bazar_entries',
                        'deposits','expenses')
      and p.proname = 'prevent_locked_month_write'
      and not t.tgisinternal
  loop
    execute format('drop trigger if exists %I on public.%I',
      r.tgname, r.tbl);
  end loop;
end $$;

do $$
declare t text;
begin
  foreach t in array array['meal_entries','bazar_entries','deposits','expenses']
  loop
    execute format('drop trigger if exists locked_guard on public.%I', t);
    execute format('drop trigger if exists %I on public.%I',
      t || '_locked_guard', t);
    execute format('drop trigger if exists %I on public.%I',
      t || '_period_guard', t);
  end loop;
end $$;

drop function if exists public.prevent_locked_month_write() cascade;

-- 0b. Foreign TABLE-returning summary functions. CREATE OR
-- REPLACE cannot change a return type, so drop before the
-- jsonb versions are created in section 10. Dropping them
-- first also frees expense_share_for from any dependency.
drop function if exists public.dashboard_summary(uuid, int, int);
drop function if exists public.member_balances(uuid, int, int);

-- 1. Periods. One open period per mess at most.
create table if not exists public.accounting_periods (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  start_date date not null default current_date,
  end_date date,
  status text not null default 'open' check (status in ('open','closed')),
  closed_by uuid references auth.users(id),
  closed_at timestamptz,
  created_at timestamptz not null default now()
);

create unique index if not exists accounting_periods_one_open_idx
  on public.accounting_periods (mess_id) where status = 'open';
create index if not exists accounting_periods_mess_created_idx
  on public.accounting_periods (mess_id, created_at desc);

alter table public.accounting_periods enable row level security;

drop policy if exists "accounting_periods: read by members"
  on public.accounting_periods;
create policy "accounting_periods: read by members"
  on public.accounting_periods for select
  using (public.is_mess_member(mess_id));

grant select on public.accounting_periods to authenticated;

-- 2. period_id on every entry table.
do $$
declare t text;
begin
  foreach t in array array['meal_entries','bazar_entries','deposits','expenses']
  loop
    execute format(
      'alter table public.%I add column if not exists period_id uuid '
      'references public.accounting_periods(id)', t);
    execute format(
      'create index if not exists %I on public.%I (period_id)',
      t || '_period_idx', t);
  end loop;
end $$;

-- 3. Backfill: one open period per existing mess, starting at
-- its earliest entry (or today), and stamp existing entries.
insert into public.accounting_periods (mess_id, start_date)
select m.id,
       coalesce(
         (select min(entry_date) from (
            select entry_date from public.meal_entries where mess_id = m.id
            union all
            select entry_date from public.bazar_entries where mess_id = m.id
            union all
            select entry_date from public.deposits where mess_id = m.id
            union all
            select entry_date from public.expenses where mess_id = m.id
          ) e),
         current_date)
from public.messes m
where not exists (
  select 1 from public.accounting_periods p
  where p.mess_id = m.id and p.status = 'open'
);

do $$
declare t text;
begin
  foreach t in array array['meal_entries','bazar_entries','deposits','expenses']
  loop
    execute format(
      'update public.%I e set period_id = p.id '
      'from public.accounting_periods p '
      'where p.mess_id = e.mess_id and p.status = ''open'' '
      'and e.period_id is null', t);
  end loop;
end $$;

-- New messes get their first open period automatically.
create or replace function public.create_first_period()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into public.accounting_periods (mess_id, start_date)
  values (new.id, current_date)
  on conflict do nothing;
  return new;
end;
$$;

drop trigger if exists messes_first_period on public.messes;
create trigger messes_first_period
  after insert on public.messes
  for each row execute function public.create_first_period();

-- 4. Notification kinds for period events.
alter table public.mess_notifications
  drop constraint if exists mess_notifications_kind_check;
alter table public.mess_notifications
  add constraint mess_notifications_kind_check
  check (kind in ('meal', 'bazar', 'deposit', 'expense', 'notice',
                  'join_request', 'join_approved',
                  'meal_request', 'meal_request_decided', 'permission',
                  'month_closed', 'month_started'));

-- 5. Entry guard: stamp the open period on insert; block writes
-- to a closed period; block meal before any bazar in the period.
create or replace function public.guard_entry_period()
returns trigger
language plpgsql security definer set search_path = public
as $$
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

  -- UPDATE / DELETE: a closed period is locked.
  if old.period_id is not null and exists (
    select 1 from public.accounting_periods
    where id = old.period_id and status = 'closed'
  ) then
    raise exception 'month_closed';
  end if;
  return coalesce(new, old);
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['meal_entries','bazar_entries','deposits','expenses']
  loop
    execute format('drop trigger if exists %I on public.%I',
      t || '_period_guard', t);
    execute format(
      'create trigger %I before insert or update or delete on public.%I
       for each row execute function public.guard_entry_period()',
      t || '_period_guard', t);
  end loop;
end $$;

-- 6. Close current period (manager, any day) + notify everyone.
create or replace function public.close_current_period(p_mess_id uuid)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_period public.accounting_periods;
  v_member uuid;
  v_mess_name text;
begin
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  select * into v_period from public.accounting_periods
  where mess_id = p_mess_id and status = 'open';
  if not found then
    raise exception 'no_open_period';
  end if;

  update public.accounting_periods
  set status = 'closed', end_date = current_date,
      closed_by = auth.uid(), closed_at = now()
  where id = v_period.id;

  select name into v_mess_name from public.messes where id = p_mess_id;
  for v_member in
    select user_id from public.mess_members
    where mess_id = p_mess_id and status = 'active'
  loop
    insert into public.mess_notifications (mess_id, user_id, kind, title, body)
    values (
      p_mess_id, v_member, 'month_closed', 'মাস বন্ধ হয়েছে',
      coalesce(v_mess_name, 'মেস') || '-এর এই মাসের হিসাব বন্ধ করা হয়েছে। '
      'মাসিক রিপোর্ট দেখে নিন।'
    );
  end loop;

  return jsonb_build_object(
    'period_id', v_period.id,
    'start_date', v_period.start_date,
    'end_date', current_date
  );
end;
$$;
grant execute on function public.close_current_period(uuid) to authenticated;

-- 7. Start a new period, same members (membership untouched).
create or replace function public.start_new_period(p_mess_id uuid)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_period public.accounting_periods;
  v_member uuid;
  v_mess_name text;
begin
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  if exists (
    select 1 from public.accounting_periods
    where mess_id = p_mess_id and status = 'open'
  ) then
    raise exception 'period_already_open';
  end if;

  insert into public.accounting_periods (mess_id, start_date)
  values (p_mess_id, current_date)
  returning * into v_period;

  select name into v_mess_name from public.messes where id = p_mess_id;
  for v_member in
    select user_id from public.mess_members
    where mess_id = p_mess_id and status = 'active'
  loop
    insert into public.mess_notifications (mess_id, user_id, kind, title, body)
    values (
      p_mess_id, v_member, 'month_started', 'নতুন মাস শুরু হয়েছে',
      coalesce(v_mess_name, 'মেস') || '-এর নতুন মাসের হিসাব শুরু হয়েছে।'
    );
  end loop;

  return jsonb_build_object(
    'period_id', v_period.id,
    'start_date', v_period.start_date
  );
end;
$$;
grant execute on function public.start_new_period(uuid) to authenticated;

-- 8. Current open period id (app detailed view / guards).
create or replace function public.current_period_id(p_mess_id uuid)
returns uuid
language sql security definer set search_path = public stable
as $$
  select id from public.accounting_periods
  where mess_id = p_mess_id and status = 'open'
    and public.is_mess_member(p_mess_id);
$$;
grant execute on function public.current_period_id(uuid) to authenticated;

-- 9. Meal request re-send after a decision: the old unique key
-- covered decided rows too, so a fresh request for the same
-- date+type could never be created. Unique only while pending.
alter table public.meal_requests
  drop constraint if exists meal_requests_mess_id_user_id_request_date_meal_type_key;
create unique index if not exists meal_requests_pending_unique
  on public.meal_requests (mess_id, user_id, request_date, meal_type)
  where status = 'pending';

-- 10a. expense_share_for (from 00007): missing on the live DB,
-- but the calendar-range branches below call it. Drop first so
-- a foreign version with a different return type cannot block
-- creation; the dependent summary functions were dropped in 0b.
-- expense_shares must exist for the SQL bodies below to
-- validate at creation; no-op where 00007 already applied.
create table if not exists public.expense_shares (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (expense_id, user_id)
);
alter table public.expense_shares enable row level security;
drop policy if exists "expense_shares: read by members"
  on public.expense_shares;
create policy "expense_shares: read by members" on public.expense_shares
  for select using (
    exists (
      select 1 from public.expenses e
      where e.id = expense_id and public.is_mess_member(e.mess_id)
    )
  );
drop policy if exists "expense_shares: write by manager"
  on public.expense_shares;
create policy "expense_shares: write by manager" on public.expense_shares
  for all
  using (
    exists (
      select 1 from public.expenses e
      where e.id = expense_id
        and public.mess_role_of(e.mess_id) = 'manager'
    )
  )
  with check (
    exists (
      select 1 from public.expenses e
      where e.id = expense_id
        and public.mess_role_of(e.mess_id) = 'manager'
    )
  );
grant select, insert, update, delete on public.expense_shares
  to authenticated;

drop function if exists public.expense_share_for(uuid, date, date, uuid);
create function public.expense_share_for(
  p_mess_id uuid, p_start date, p_end date, p_user_id uuid
)
returns numeric
language sql stable security definer set search_path = public
as $$
  select coalesce(sum(
    case
      when share_count = 0 then
        amount / nullif((
          select count(*) from public.mess_members
          where mess_id = p_mess_id and status = 'active'
        ), 0)
      when has_share then amount / share_count
      else 0
    end
  ), 0)
  from (
    select
      e.amount,
      (select count(*) from public.expense_shares s
       where s.expense_id = e.id) as share_count,
      exists (
        select 1 from public.expense_shares s
        where s.expense_id = e.id and s.user_id = p_user_id
      ) as has_share
    from public.expenses e
    where e.mess_id = p_mess_id
      and e.entry_date >= p_start and e.entry_date < p_end
  ) x;
$$;

-- 10. Summary/balances period-aware: when the requested month is
-- the current calendar month and an open period exists, figures
-- cover that period only (a period closed/started mid-month must
-- not mix with the previous period). Other months keep the
-- calendar range.
create or replace function public.expense_share_for_period(
  p_mess_id uuid, p_period_id uuid, p_user_id uuid
)
returns numeric
language sql stable security definer set search_path = public
as $$
  select coalesce(sum(
    case
      when share_count = 0 then
        amount / nullif((
          select count(*) from public.mess_members
          where mess_id = p_mess_id and status = 'active'
        ), 0)
      when has_share then amount / share_count
      else 0
    end
  ), 0)
  from (
    select
      e.amount,
      (select count(*) from public.expense_shares s
       where s.expense_id = e.id) as share_count,
      exists (
        select 1 from public.expense_shares s
        where s.expense_id = e.id and s.user_id = p_user_id
      ) as has_share
    from public.expenses e
    where e.mess_id = p_mess_id and e.period_id = p_period_id
  ) x;
$$;

create or replace function public.dashboard_summary(
  p_mess_id uuid, p_year int, p_month int
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_start date := make_date(p_year, p_month, 1);
  v_end date := (make_date(p_year, p_month, 1) + interval '1 month')::date;
  v_period uuid;
  v_use_period boolean;
  v_members int;
  v_total_meals numeric;
  v_total_bazar numeric;
  v_total_deposits numeric;
  v_total_expenses numeric;
  v_rate numeric;
  v_my_meals numeric;
  v_my_deposits numeric;
  v_my_share numeric;
  v_my_cost numeric;
begin
  if not public.is_mess_member(p_mess_id) then
    raise exception 'not_a_member';
  end if;

  select id into v_period from public.accounting_periods
  where mess_id = p_mess_id and status = 'open';
  v_use_period := v_period is not null
    and p_year = extract(year from current_date)::int
    and p_month = extract(month from current_date)::int;

  select count(*) into v_members from public.mess_members
  where mess_id = p_mess_id and status = 'active';

  select coalesce(sum(quantity),0) into v_total_meals
  from public.meal_entries
  where mess_id = p_mess_id
    and (case when v_use_period then period_id = v_period
              else entry_date >= v_start and entry_date < v_end end);
  select coalesce(sum(amount),0) into v_total_bazar
  from public.bazar_entries
  where mess_id = p_mess_id
    and (case when v_use_period then period_id = v_period
              else entry_date >= v_start and entry_date < v_end end);
  select coalesce(sum(amount),0) into v_total_deposits
  from public.deposits
  where mess_id = p_mess_id
    and (case when v_use_period then period_id = v_period
              else entry_date >= v_start and entry_date < v_end end);
  select coalesce(sum(amount),0) into v_total_expenses
  from public.expenses
  where mess_id = p_mess_id
    and (case when v_use_period then period_id = v_period
              else entry_date >= v_start and entry_date < v_end end);

  v_rate := case when v_total_meals > 0
                 then v_total_bazar / v_total_meals else 0 end;

  select coalesce(sum(quantity),0) into v_my_meals
  from public.meal_entries
  where mess_id = p_mess_id and user_id = auth.uid()
    and (case when v_use_period then period_id = v_period
              else entry_date >= v_start and entry_date < v_end end);
  select coalesce(sum(amount),0) into v_my_deposits
  from public.deposits
  where mess_id = p_mess_id and user_id = auth.uid()
    and (case when v_use_period then period_id = v_period
              else entry_date >= v_start and entry_date < v_end end);

  v_my_share := case when v_use_period
    then public.expense_share_for_period(p_mess_id, v_period, auth.uid())
    else public.expense_share_for(p_mess_id, v_start, v_end, auth.uid())
  end;
  v_my_cost := v_my_meals * v_rate + v_my_share;

  return jsonb_build_object(
    'member_count', v_members,
    'total_meals', v_total_meals,
    'total_bazar', v_total_bazar,
    'total_deposits', v_total_deposits,
    'total_expenses', v_total_expenses,
    'meal_rate', round(v_rate, 2),
    'mess_balance', v_total_deposits - v_total_bazar - v_total_expenses,
    'my_meals', v_my_meals,
    'my_deposits', v_my_deposits,
    'my_cost', round(v_my_cost, 2),
    'my_balance', round(v_my_deposits - v_my_cost, 2)
  );
end;
$$;
grant execute on function public.dashboard_summary(uuid, int, int)
  to authenticated;

create or replace function public.member_balances(
  p_mess_id uuid, p_year int, p_month int
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_start date := make_date(p_year, p_month, 1);
  v_end date := (make_date(p_year, p_month, 1) + interval '1 month')::date;
  v_period uuid;
  v_use_period boolean;
  v_total_meals numeric;
  v_total_bazar numeric;
  v_rate numeric;
  v_result jsonb;
begin
  if not public.is_mess_member(p_mess_id) then
    raise exception 'not_a_member';
  end if;
  select id into v_period from public.accounting_periods
  where mess_id = p_mess_id and status = 'open';
  v_use_period := v_period is not null
    and p_year = extract(year from current_date)::int
    and p_month = extract(month from current_date)::int;

  select coalesce(sum(quantity),0) into v_total_meals
  from public.meal_entries
  where mess_id = p_mess_id
    and (case when v_use_period then period_id = v_period
              else entry_date >= v_start and entry_date < v_end end);
  select coalesce(sum(amount),0) into v_total_bazar
  from public.bazar_entries
  where mess_id = p_mess_id
    and (case when v_use_period then period_id = v_period
              else entry_date >= v_start and entry_date < v_end end);
  v_rate := case when v_total_meals > 0
                 then v_total_bazar / v_total_meals else 0 end;

  select coalesce(jsonb_agg(row_to_json(t) order by t.name), '[]'::jsonb)
  into v_result
  from (
    select
      mm.user_id,
      coalesce(p.full_name, '') as name,
      mm.role,
      coalesce(m.meals, 0) as meals,
      coalesce(d.deposits, 0) as deposits,
      round(coalesce(m.meals,0) * v_rate
        + case when v_use_period
            then public.expense_share_for_period(
              p_mess_id, v_period, mm.user_id)
            else public.expense_share_for(
              p_mess_id, v_start, v_end, mm.user_id) end,
        2) as cost,
      round(coalesce(d.deposits,0)
        - coalesce(m.meals,0) * v_rate
        - case when v_use_period
            then public.expense_share_for_period(
              p_mess_id, v_period, mm.user_id)
            else public.expense_share_for(
              p_mess_id, v_start, v_end, mm.user_id) end,
        2) as balance
    from public.mess_members mm
    left join public.profiles p on p.id = mm.user_id
    left join (
      select user_id, sum(quantity) as meals from public.meal_entries
      where mess_id = p_mess_id
        and (case when v_use_period then period_id = v_period
                  else entry_date >= v_start and entry_date < v_end end)
      group by user_id
    ) m on m.user_id = mm.user_id
    left join (
      select user_id, sum(amount) as deposits from public.deposits
      where mess_id = p_mess_id
        and (case when v_use_period then period_id = v_period
                  else entry_date >= v_start and entry_date < v_end end)
      group by user_id
    ) d on d.user_id = mm.user_id
    where mm.mess_id = p_mess_id and mm.status = 'active'
  ) t;
  return v_result;
end;
$$;
grant execute on function public.member_balances(uuid, int, int)
  to authenticated;

-- Push notifications: FCM device token per user.
alter table public.profiles
  add column if not exists fcm_token text;

notify pgrst, 'reload schema';
