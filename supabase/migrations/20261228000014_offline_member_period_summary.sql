-- মিল আড্ডা — offline member repair + period summaries
-- 2026-12-28. Live-DB facts behind this migration:
--   * profiles has id/full_name/phone/avatar_url/created_at/
--     updated_at/email/fcm_token but NO is_offline, while
--     add_offline_member exists and its body references
--     profiles.is_offline -- so a manager adding an offline
--     member (e.g. an .invalid email with no auth account)
--     hits a runtime error ('কিছু একটা সমস্যা' in the app).
--   * expense_shares (created in 00013) still carries a
--     user_id FK to auth.users, which blocks expense shares
--     for offline members.
--   * accounting_periods + period_id on the entry tables are
--     live from 00013, but there is no summary/balances RPC
--     that takes an explicit period_id: dashboard_summary /
--     member_balances (00013) only use the open period when
--     the requested month is the current calendar month, so a
--     closed period cannot be summarised on its own.
-- This migration re-applies the offline-member parts of 00011
-- (column, FK drops, both functions) and adds explicit
-- period-filtered summary/balances RPCs.
-- Idempotent: safe to re-run.
--
-- Markers for verification before Run:
--   is_offline / add_offline_member / claim_offline_memberships
--   / dashboard_summary_period / member_balances_period
--   / period_not_found / notify_entry_insert / bangla_date_text
--   / notification_amount_text / হিসাব যোগ হয়েছে
--   / bazar_duty / notify_bazar_duty_insert
--   / bazar_duties_notify_insert / আজ আপনার বাজার আছে
--
-- NOTE: needs Rayhan's approval before running (standing rule).

-- 1. Offline flag on profiles (email already live; the
-- if-not-exists keeps this self-contained like 00011).
alter table public.profiles
  add column if not exists is_offline boolean not null default false;
alter table public.profiles
  add column if not exists email text;

-- Offline uuids have no auth.users row, so the foreign keys to
-- auth.users on the member columns must go. Constraint names are
-- looked up in pg_constraint, never guessed. Only FKs whose
-- referenced table is auth.users and whose column is listed here
-- are dropped; created_by columns keep their FK (always a real
-- signed-in user). Same lookup as 00011.
do $$
declare
  r record;
begin
  for r in
    select c.conname, t.relname as table_name
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    join pg_class rt on rt.oid = c.confrelid
    join pg_namespace rn on rn.oid = rt.relnamespace
    join pg_attribute a
      on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
    where c.contype = 'f'
      and n.nspname = 'public'
      and rn.nspname = 'auth' and rt.relname = 'users'
      and (t.relname, a.attname) in (
        ('profiles', 'id'),
        ('mess_members', 'user_id'),
        ('meal_entries', 'user_id'),
        ('bazar_entries', 'buyer_id'),
        ('deposits', 'user_id'),
        ('expense_shares', 'user_id'),
        ('bazar_duties', 'user_id'),
        ('meal_requests', 'user_id')
      )
  loop
    execute format(
      'alter table public.%I drop constraint %I',
      r.table_name, r.conname
    );
  end loop;
end;
$$;

-- 2. Offline-member functions, recreated exactly as in 00011.
-- Manager adds a member by name. If the email belongs to a
-- real account, that account is added directly (it sees the
-- mess on login). An email with no auth account (e.g. an
-- .invalid address) becomes an offline profile. One email =
-- one mess: a real user already active/pending anywhere, or an
-- offline profile with the same email in another mess, raises
-- already_in_mess.
drop function if exists public.add_offline_member(uuid, text);
create or replace function public.add_offline_member(
  p_mess_id uuid, p_name text,
  p_email text default null, p_role text default 'member'
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_id uuid := gen_random_uuid();
  v_name text := trim(coalesce(p_name, ''));
  v_email text := nullif(lower(trim(coalesce(p_email, ''))), '');
  v_role text := case when p_role = 'manager' then 'manager'
                      else 'member' end;
  v_real_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  if v_name = '' then
    raise exception 'member_name_required';
  end if;
  if v_email is not null then
    select id into v_real_id from auth.users
    where lower(email) = v_email limit 1;
    if v_real_id is not null then
      if exists (
        select 1 from public.mess_members
        where user_id = v_real_id and status in ('active', 'pending')
      ) then
        raise exception 'already_in_mess';
      end if;
      insert into public.mess_members (mess_id, user_id, role, status)
      values (p_mess_id, v_real_id, v_role, 'active')
      on conflict (mess_id, user_id)
      do update set role = excluded.role, status = 'active';
      return jsonb_build_object(
        'id', v_real_id, 'name', v_name, 'is_offline', false,
        'email', v_email, 'role', v_role
      );
    end if;
    if exists (
      select 1 from public.profiles pr
      join public.mess_members mm on mm.user_id = pr.id
      where pr.is_offline and lower(pr.email) = v_email
        and mm.status in ('active', 'pending')
    ) then
      raise exception 'already_in_mess';
    end if;
  end if;
  insert into public.profiles (id, full_name, is_offline, email)
  values (v_id, v_name, true, v_email);
  insert into public.mess_members (mess_id, user_id, role, status)
  values (p_mess_id, v_id, v_role, 'active');
  return jsonb_build_object(
    'id', v_id, 'name', v_name, 'is_offline', true,
    'email', v_email, 'role', v_role
  );
end;
$$;

grant execute on function public.add_offline_member(uuid, text, text, text)
  to authenticated;

-- After login: if an offline profile carries my email, its
-- membership and entries become mine. Skipped when I already
-- belong to a mess (one email = one mess).
create or replace function public.claim_offline_memberships()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_email text;
  v_off record;
  v_claimed int := 0;
begin
  if v_me is null then
    raise exception 'not_signed_in';
  end if;
  if exists (
    select 1 from public.mess_members
    where user_id = v_me and status in ('active', 'pending')
  ) then
    return jsonb_build_object('claimed', 0, 'skipped', true);
  end if;
  select lower(email) into v_email from auth.users where id = v_me;
  if v_email is null then
    return jsonb_build_object('claimed', 0);
  end if;
  for v_off in
    select pr.id from public.profiles pr
    where pr.is_offline and lower(pr.email) = v_email
  loop
    update public.mess_members set user_id = v_me
    where user_id = v_off.id;
    update public.meal_entries set user_id = v_me
    where user_id = v_off.id;
    update public.bazar_entries set buyer_id = v_me
    where buyer_id = v_off.id;
    update public.deposits set user_id = v_me
    where user_id = v_off.id;
    update public.expense_shares set user_id = v_me
    where user_id = v_off.id;
    update public.bazar_duties set user_id = v_me
    where user_id = v_off.id;
    update public.meal_requests set user_id = v_me
    where user_id = v_off.id;
    delete from public.profiles where id = v_off.id;
    v_claimed := v_claimed + 1;
    exit; -- one mess only
  end loop;
  return jsonb_build_object('claimed', v_claimed);
end;
$$;

grant execute on function public.claim_offline_memberships()
  to authenticated;

-- 3. Explicit period summaries. Same jsonb keys as
-- dashboard_summary / member_balances in 00013, but filtered
-- by period_id only (no calendar-range branch), so a closed
-- period can be summarised exactly. Membership is checked
-- first; a period that does not belong to the mess (or a null
-- period id) raises period_not_found.
-- expense_share_for_period already exists from 00013.
-- Drop first so a foreign version with a different return type
-- cannot block creation (same guard as 00013 section 0b).
drop function if exists public.dashboard_summary_period(uuid, uuid);
create function public.dashboard_summary_period(
  p_mess_id uuid, p_period_id uuid
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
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
  if not exists (
    select 1 from public.accounting_periods
    where id = p_period_id and mess_id = p_mess_id
  ) then
    raise exception 'period_not_found';
  end if;

  select count(*) into v_members from public.mess_members
  where mess_id = p_mess_id and status = 'active';

  select coalesce(sum(quantity),0) into v_total_meals
  from public.meal_entries
  where mess_id = p_mess_id and period_id = p_period_id;
  select coalesce(sum(amount),0) into v_total_bazar
  from public.bazar_entries
  where mess_id = p_mess_id and period_id = p_period_id;
  select coalesce(sum(amount),0) into v_total_deposits
  from public.deposits
  where mess_id = p_mess_id and period_id = p_period_id;
  select coalesce(sum(amount),0) into v_total_expenses
  from public.expenses
  where mess_id = p_mess_id and period_id = p_period_id;

  v_rate := case when v_total_meals > 0
                 then v_total_bazar / v_total_meals else 0 end;

  select coalesce(sum(quantity),0) into v_my_meals
  from public.meal_entries
  where mess_id = p_mess_id and user_id = auth.uid()
    and period_id = p_period_id;
  select coalesce(sum(amount),0) into v_my_deposits
  from public.deposits
  where mess_id = p_mess_id and user_id = auth.uid()
    and period_id = p_period_id;

  v_my_share := public.expense_share_for_period(
    p_mess_id, p_period_id, auth.uid());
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
grant execute on function public.dashboard_summary_period(uuid, uuid)
  to authenticated;

drop function if exists public.member_balances_period(uuid, uuid);
create function public.member_balances_period(
  p_mess_id uuid, p_period_id uuid
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_total_meals numeric;
  v_total_bazar numeric;
  v_rate numeric;
  v_result jsonb;
begin
  if not public.is_mess_member(p_mess_id) then
    raise exception 'not_a_member';
  end if;
  if not exists (
    select 1 from public.accounting_periods
    where id = p_period_id and mess_id = p_mess_id
  ) then
    raise exception 'period_not_found';
  end if;

  select coalesce(sum(quantity),0) into v_total_meals
  from public.meal_entries
  where mess_id = p_mess_id and period_id = p_period_id;
  select coalesce(sum(amount),0) into v_total_bazar
  from public.bazar_entries
  where mess_id = p_mess_id and period_id = p_period_id;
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
        + public.expense_share_for_period(
            p_mess_id, p_period_id, mm.user_id),
        2) as cost,
      round(coalesce(d.deposits,0)
        - coalesce(m.meals,0) * v_rate
        - public.expense_share_for_period(
            p_mess_id, p_period_id, mm.user_id),
        2) as balance
    from public.mess_members mm
    left join public.profiles p on p.id = mm.user_id
    left join (
      select user_id, sum(quantity) as meals from public.meal_entries
      where mess_id = p_mess_id and period_id = p_period_id
      group by user_id
    ) m on m.user_id = mm.user_id
    left join (
      select user_id, sum(amount) as deposits from public.deposits
      where mess_id = p_mess_id and period_id = p_period_id
      group by user_id
    ) d on d.user_id = mm.user_id
    where mm.mess_id = p_mess_id and mm.status = 'active'
  ) t;
  return v_result;
end;
$$;
grant execute on function public.member_balances_period(uuid, uuid)
  to authenticated;

-- 4. Make PostgREST pick up the new column and functions.
notify pgrst, 'reload schema';

-- 5. Notification feed repair.
-- Live mess_notifications columns: id, mess_id, user_id,
-- actor_id, type, title, body, is_read, created_at, kind.
-- The live notify trigger is a foreign version: it inserts a
-- raw ISO date ('2026-12-28') or bare amount ('৳3000.00') as
-- the title and never sets kind, so kind sits at its 'notice'
-- default and the feed labels everything নোটিশ. This section
-- replaces that trigger with the 00007 version (kind AND type
-- set, actor_id = created_by, proper Bengali title/body with
-- who/amount/date), recreates the triggers on the 4 entry
-- tables, and backfills the bad rows already written.
-- Idempotent: safe to re-run; good rows are never touched.

-- 5a. Columns the trigger writes, if a database is missing
-- any of them (all already live; no-ops there).
alter table public.mess_notifications
  add column if not exists kind text not null default 'notice';
alter table public.mess_notifications
  add column if not exists type text not null default 'notice';
alter table public.mess_notifications
  add column if not exists actor_id uuid;
alter table public.mess_notifications
  add column if not exists is_read boolean not null default false;
-- The trigger also reads new.note on every entry table.
alter table public.meal_entries
  add column if not exists note text;
alter table public.bazar_entries
  add column if not exists note text;
alter table public.deposits
  add column if not exists note text;
alter table public.expenses
  add column if not exists note text;

-- 5b. kind must accept every kind the app/trigger writes. A
-- foreign check constraint with another name could block
-- 'deposit' etc., so drop any check constraint mentioning
-- kind, then add the known one (same list as 00013).
do $$
declare
  r record;
begin
  for r in
    select c.conname
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where c.contype = 'c'
      and n.nspname = 'public'
      and t.relname = 'mess_notifications'
      and pg_get_constraintdef(c.oid) ilike '%kind%'
  loop
    execute format(
      'alter table public.mess_notifications drop constraint %I',
      r.conname
    );
  end loop;
end;
$$;
alter table public.mess_notifications
  add constraint mess_notifications_kind_check
  check (kind in ('meal', 'bazar', 'deposit', 'expense', 'notice',
                  'join_request', 'join_approved',
                  'meal_request', 'meal_request_decided', 'bazar_duty',
                  'permission',
                  'month_closed', 'month_started'));

-- 5c. Helpers: Bangla month names and clean amounts
-- (3000.00 -> 3000, 1250.50 -> 1250.5).
create or replace function public.bangla_date_text(p_date date)
returns text
language sql immutable
as $$
  select extract(day from p_date)::int || ' ' ||
    (array['জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
           'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর',
           'ডিসেম্বর'])[extract(month from p_date)::int] || ' ' ||
    extract(year from p_date)::int;
$$;

-- Same, from an ISO text piece; null instead of an error for
-- impossible dates like 2026-02-31 (backfill safety).
create or replace function public.bangla_date_text(p_iso text)
returns text
language plpgsql immutable
as $$
begin
  return public.bangla_date_text(substring(p_iso from 1 for 10)::date);
exception when others then
  return null;
end;
$$;

create or replace function public.notification_amount_text(p_amount numeric)
returns text
language sql immutable
as $$
  select case
    when p_amount is null then null
    when p_amount = trunc(p_amount) then trunc(p_amount)::bigint::text
    else regexp_replace(
           regexp_replace(to_char(p_amount, 'FM999999990.00'),
                          '0+$', ''),
           '\.$', '')
  end;
$$;

-- 5d. The correct entry trigger (based on 00007): kind AND
-- type both set to the real kind, actor_id = created_by,
-- Bengali title/body naming who, the amount and the date.
create or replace function public.notify_entry_insert()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_name text;
  v_kind text;
  v_title text;
  v_body text;
  v_date text := public.bangla_date_text(new.entry_date);
begin
  if tg_table_name = 'meal_entries' then
    v_kind := 'meal';
    select coalesce(nullif(trim(full_name), ''), 'সদস্য') into v_name
    from public.profiles where id = new.user_id;
    v_title := 'মিল যোগ হয়েছে';
    v_body := coalesce(v_name, 'সদস্য') || '-এর ' ||
      public.notification_amount_text(new.quantity) ||
      ' মিল যোগ হয়েছে (' || v_date || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' নোট: ' || trim(new.note) else '' end;
  elsif tg_table_name = 'bazar_entries' then
    v_kind := 'bazar';
    if new.buyer_id is not null then
      select coalesce(nullif(trim(full_name), ''), 'সদস্য') into v_name
      from public.profiles where id = new.buyer_id;
    end if;
    v_title := 'বাজার খরচ যোগ হয়েছে';
    v_body := case when v_name is not null
                   then v_name || '-এর বাজার: ' else '' end ||
      public.notification_amount_text(new.amount) ||
      ' টাকা বাজার খরচ যোগ হয়েছে (' || v_date || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' বিবরণ: ' || trim(new.note) else '' end;
  elsif tg_table_name = 'deposits' then
    v_kind := 'deposit';
    select coalesce(nullif(trim(full_name), ''), 'সদস্য') into v_name
    from public.profiles where id = new.user_id;
    v_title := 'টাকা জমা হয়েছে';
    v_body := coalesce(v_name, 'সদস্য') || '-এর নামে ' ||
      public.notification_amount_text(new.amount) ||
      ' টাকা জমা হয়েছে (' || v_date || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' নোট: ' || trim(new.note) else '' end;
  elsif tg_table_name = 'expenses' then
    v_kind := 'expense';
    v_title := 'অন্যান্য খরচ যোগ হয়েছে';
    v_body := new.category || ' খাতে ' ||
      public.notification_amount_text(new.amount) ||
      ' টাকা খরচ যোগ হয়েছে (' || v_date || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' নোট: ' || trim(new.note) else '' end;
  else
    return new;
  end if;

  insert into public.mess_notifications
    (mess_id, user_id, actor_id, type, kind, title, body)
  values
    (new.mess_id, null, new.created_by, v_kind, v_kind, v_title, v_body);
  return new;
end;
$$;

-- 5e. Recreate the triggers. First drop any existing notify
-- trigger on the 4 entry tables (the foreign one may have a
-- different name; leaving it would double-notify). The period
-- guard triggers are untouched: neither their names nor
-- their function mention notif.
do $$
declare
  r record;
  t text;
begin
  for r in
    select tg.tgname, tbl.relname as table_name
    from pg_trigger tg
    join pg_class tbl on tbl.oid = tg.tgrelid
    join pg_namespace n on n.oid = tbl.relnamespace
    join pg_proc p on p.oid = tg.tgfoid
    where not tg.tgisinternal
      and n.nspname = 'public'
      and tbl.relname in
        ('meal_entries', 'bazar_entries', 'deposits', 'expenses')
      and (tg.tgname ilike '%notif%' or p.proname ilike '%notif%')
  loop
    execute format('drop trigger if exists %I on public.%I',
      r.tgname, r.table_name);
  end loop;

  foreach t in array
    array['meal_entries', 'bazar_entries', 'deposits', 'expenses']
  loop
    execute format(
      'create trigger %I after insert on public.%I
       for each row execute function public.notify_entry_insert()',
      t || '_notify_insert', t);
  end loop;
end;
$$;

-- 5f. Backfill bad rows.
-- First sync kind/type where one side knows the real kind
-- and the other still sits at the 'notice' default.
update public.mess_notifications
set kind = type
where (kind is null or kind = 'notice')
  and type in ('meal', 'bazar', 'deposit', 'expense',
               'join_request', 'join_approved',
               'meal_request', 'meal_request_decided', 'bazar_duty',
               'permission', 'month_closed', 'month_started');

update public.mess_notifications
set type = kind
where (type is null or type = 'notice')
  and kind in ('meal', 'bazar', 'deposit', 'expense',
               'join_request', 'join_approved',
               'meal_request', 'meal_request_decided', 'bazar_duty',
               'permission', 'month_closed', 'month_started');

-- Then repair rows whose title or body is only an ISO date
-- or a bare amount. The amount/date pieces are kept and
-- composed into a readable Bengali body; a readable body is
-- kept as-is with the missing date/amount appended. Rows
-- whose kind is still unknown ('notice' on both sides) get
-- the generic title 'হিসাব যোগ হয়েছে' — the amount/date
-- pattern proves an entry was added, but not which kind.
-- After this update no repaired row matches the bad pattern
-- again, so re-running changes nothing.
with bad as (
  select
    n.id,
    n.kind,
    n.title,
    n.body,
    (n.title ~ '^\d{4}-\d{2}-\d{2}'
      or n.title ~ '^\s*৳?\s*[0-9][0-9,]*(\.[0-9]+)?\s*(টাকা)?\s*$'
      or trim(n.title) = '') as title_bad,
    (n.body ~ '^\d{4}-\d{2}-\d{2}'
      or n.body ~ '^\s*৳?\s*[0-9][0-9,]*(\.[0-9]+)?\s*(টাকা)?\s*$'
      or trim(n.body) = '') as body_bad,
    public.notification_amount_text(
      case
        when n.title ~ '^\s*৳?\s*[0-9][0-9,]*(\.[0-9]+)?\s*(টাকা)?\s*$'
          then regexp_replace(n.title, '[^0-9.]', '', 'g')::numeric
        when n.body ~ '^\s*৳?\s*[0-9][0-9,]*(\.[0-9]+)?\s*(টাকা)?\s*$'
          then regexp_replace(n.body, '[^0-9.]', '', 'g')::numeric
      end
    ) as amount_text,
    case
      when n.title ~ '^\d{4}-\d{2}-\d{2}'
        then public.bangla_date_text(n.title)
      when n.body ~ '^\d{4}-\d{2}-\d{2}'
        then public.bangla_date_text(n.body)
    end as date_text
  from public.mess_notifications n
  where n.title ~ '^\d{4}-\d{2}-\d{2}'
     or n.title ~ '^\s*৳?\s*[0-9][0-9,]*(\.[0-9]+)?\s*(টাকা)?\s*$'
     or trim(n.title) = ''
     or n.body ~ '^\d{4}-\d{2}-\d{2}'
     or n.body ~ '^\s*৳?\s*[0-9][0-9,]*(\.[0-9]+)?\s*(টাকা)?\s*$'
     or trim(n.body) = ''
)
update public.mess_notifications n
set
  title = case
    when not b.title_bad then n.title
    else case b.kind
      when 'meal' then 'মিল যোগ হয়েছে'
      when 'deposit' then 'টাকা জমা হয়েছে'
      when 'bazar' then 'বাজার খরচ যোগ হয়েছে'
      when 'expense' then 'অন্যান্য খরচ যোগ হয়েছে'
      when 'join_request' then 'যোগ দেওয়ার অনুরোধ'
      when 'join_approved' then 'যোগ দেওয়া অনুমোদিত হয়েছে'
      when 'meal_request' then 'মিল রিকুয়েস্ট'
      when 'meal_request_decided' then 'মিল রিকুয়েস্টের সিদ্ধান্ত হয়েছে'
      when 'bazar_duty' then 'বাজার ডিউটি দেওয়া হয়েছে'
      when 'permission' then 'বিশেষ অনুমতি'
      when 'month_closed' then 'মাস বন্ধ হয়েছে'
      when 'month_started' then 'নতুন মাস শুরু হয়েছে'
      else 'হিসাব যোগ হয়েছে'
    end
  end,
  body = case
    when b.body_bad
     and b.amount_text is null and b.date_text is null
     and not b.title_bad then n.title
    when b.body_bad then
      case b.kind
        when 'meal' then
          coalesce(b.amount_text || ' মিল', 'মিল') ||
          ' যোগ হয়েছে' ||
          coalesce(' (' || b.date_text || ')', '') || '।'
        when 'deposit' then
          coalesce(b.amount_text || ' টাকা', 'টাকা') ||
          ' জমা হয়েছে' ||
          coalesce(' (' || b.date_text || ')', '') || '।'
        when 'bazar' then
          coalesce(b.amount_text || ' টাকা ', '') ||
          'বাজার খরচ যোগ হয়েছে' ||
          coalesce(' (' || b.date_text || ')', '') || '।'
        when 'expense' then
          coalesce(b.amount_text || ' টাকা ', '') ||
          'অন্যান্য খরচ যোগ হয়েছে' ||
          coalesce(' (' || b.date_text || ')', '') || '।'
        else
          coalesce(b.amount_text || ' টাকার ', '') ||
          'হিসাব যোগ হয়েছে' ||
          coalesce(' (' || b.date_text || ')', '') || '।'
      end
    else
      n.body ||
      case
        when b.date_text is not null
         and position(b.date_text in n.body) = 0
        then ' (' || b.date_text || ')'
        else ''
      end ||
      case
        when b.amount_text is not null
         and b.kind <> 'meal'
         and n.title ~ '^\s*৳?\s*[0-9][0-9,]*(\.[0-9]+)?\s*(টাকা)?\s*$'
         and position(b.amount_text in n.body) = 0
        then ' পরিমাণ: ' || b.amount_text || ' টাকা।'
        else ''
      end
  end
from bad b
where b.id = n.id;

-- 6. Make PostgREST pick up the replaced trigger function.
notify pgrst, 'reload schema';

-- 7. Bazar duty notification.
-- Assigning a duty (bazar_duties insert, manager-only by RLS)
-- must notify the assignee: one mess_notifications row with
-- user_id = assignee, so the in-app feed shows it to them and
-- the send-push webhook (user_id set = that member only)
-- pushes only them, never the whole mess. No migration so
-- far created a duty notify trigger (00006 only made the
-- table); a foreign live trigger named
-- bazar_duties_notify_insert may exist, so any existing
-- notify trigger on bazar_duties is dropped first and ours
-- takes that name. Past duties are NOT backfilled: notifying
-- for a duty already done would only confuse.
-- Idempotent: safe to re-run.

-- 7a. Who assigned the duty. bazar_duties (00006) has no
-- created_by and the app insert does not send one, so the
-- column defaults to the signed-in manager; the trigger
-- records it as the notification actor.
alter table public.bazar_duties
  add column if not exists created_by uuid default auth.uid();

-- 7b. The duty trigger. Title says আজ when the duty is today
-- (Bangladesh date, not the database session's UTC date);
-- body always carries the Bangla duty date and the note.
create or replace function public.notify_bazar_duty_insert()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_today date := (now() at time zone 'Asia/Dhaka')::date;
  v_title text := case
    when new.duty_date = v_today then 'আজ আপনার বাজার আছে'
    else 'বাজার ডিউটি দেওয়া হয়েছে'
  end;
  v_body text := public.bangla_date_text(new.duty_date) ||
    ' তারিখে আপনার বাজার ডিউটি।' ||
    case when new.note is not null and trim(new.note) <> ''
         then ' নোট: ' || trim(new.note) else '' end;
begin
  insert into public.mess_notifications
    (mess_id, user_id, actor_id, type, kind, title, body)
  values
    (new.mess_id, new.user_id,
     coalesce(new.created_by, auth.uid()),
     'bazar_duty', 'bazar_duty', v_title, v_body);
  return new;
end;
$$;

-- 7c. Replace any existing notify trigger on bazar_duties
-- (foreign version included) with bazar_duties_notify_insert,
-- so one assignment can never notify twice.
do $$
declare
  r record;
begin
  for r in
    select tg.tgname
    from pg_trigger tg
    join pg_class tbl on tbl.oid = tg.tgrelid
    join pg_namespace n on n.oid = tbl.relnamespace
    join pg_proc p on p.oid = tg.tgfoid
    where not tg.tgisinternal
      and n.nspname = 'public'
      and tbl.relname = 'bazar_duties'
      and (tg.tgname ilike '%notif%' or p.proname ilike '%notif%')
  loop
    execute format('drop trigger if exists %I on public.bazar_duties',
      r.tgname);
  end loop;

  create trigger bazar_duties_notify_insert
    after insert on public.bazar_duties
    for each row execute function public.notify_bazar_duty_insert();
end;
$$;

-- 8. Make PostgREST pick up the new column and trigger.
notify pgrst, 'reload schema';
