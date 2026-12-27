-- মিল আড্ডা — meal parts, notes, expense shares, notification feed
-- 2026-12-27. Mess Manager-inspired, all free. Roles stay manager/member.
-- Expense split: expenses WITH expense_shares rows split only among the
-- selected members; expenses WITHOUT shares split among all active
-- members (back-compat with data entered before this migration).

-- 1. Extra columns (idempotent).
alter table public.deposits
  add column if not exists note text;
alter table public.meal_entries
  add column if not exists note text;
alter table public.meal_entries
  add column if not exists breakfast numeric(4,2)
    check (breakfast is null or (breakfast >= 0 and breakfast <= 3));
alter table public.meal_entries
  add column if not exists lunch numeric(4,2)
    check (lunch is null or (lunch >= 0 and lunch <= 3));
alter table public.meal_entries
  add column if not exists dinner numeric(4,2)
    check (dinner is null or (dinner >= 0 and dinner <= 3));

-- 2. Who shares one expense.
create table if not exists public.expense_shares (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (expense_id, user_id)
);

create index if not exists expense_shares_expense_idx
  on public.expense_shares (expense_id);
create index if not exists expense_shares_user_idx
  on public.expense_shares (user_id);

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

-- 3. Notification feed. Rows are created by triggers only;
-- user_id null means every member of the mess sees it.
create table if not exists public.mess_notifications (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  kind text not null check (kind in ('meal','bazar','deposit','expense')),
  title text not null,
  body text not null,
  created_at timestamptz not null default now()
);

create index if not exists mess_notifications_mess_created_idx
  on public.mess_notifications (mess_id, created_at desc);

alter table public.mess_notifications enable row level security;

drop policy if exists "mess_notifications: read own or all"
  on public.mess_notifications;
create policy "mess_notifications: read own or all"
  on public.mess_notifications
  for select using (
    public.is_mess_member(mess_id)
    and (user_id is null or user_id = auth.uid())
  );
-- No insert/update/delete policy: clients cannot write notifications.

grant select on public.mess_notifications to authenticated;

-- 4. Auto notification on every entry insert.
create or replace function public.notify_entry_insert()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_name text;
  v_kind text;
  v_title text;
  v_body text;
begin
  if tg_table_name = 'meal_entries' then
    v_kind := 'meal';
    select coalesce(nullif(trim(full_name), ''), 'সদস্য') into v_name
    from public.profiles where id = new.user_id;
    v_title := 'মিল যোগ হয়েছে';
    v_body := coalesce(v_name, 'সদস্য') || '-এর ' ||
      trim(to_char(new.quantity, 'FM999990.00')) ||
      ' মিল যোগ হয়েছে (' || to_char(new.entry_date, 'DD Mon YYYY') || ')।';
  elsif tg_table_name = 'bazar_entries' then
    v_kind := 'bazar';
    v_title := 'বাজার খরচ যোগ হয়েছে';
    v_body := trim(to_char(new.amount, 'FM999999990.00')) ||
      ' টাকা বাজার খরচ যোগ হয়েছে (' ||
      to_char(new.entry_date, 'DD Mon YYYY') || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' বিবরণ: ' || trim(new.note) else '' end;
  elsif tg_table_name = 'deposits' then
    v_kind := 'deposit';
    select coalesce(nullif(trim(full_name), ''), 'সদস্য') into v_name
    from public.profiles where id = new.user_id;
    v_title := 'টাকা জমা হয়েছে';
    v_body := coalesce(v_name, 'সদস্য') || '-এর নামে ' ||
      trim(to_char(new.amount, 'FM999999990.00')) ||
      ' টাকা জমা হয়েছে (' || to_char(new.entry_date, 'DD Mon YYYY') || ')।' ||
      case when new.note is not null and trim(new.note) <> ''
           then ' নোট: ' || trim(new.note) else '' end;
  elsif tg_table_name = 'expenses' then
    v_kind := 'expense';
    v_title := 'অন্যান্য খরচ যোগ হয়েছে';
    v_body := new.category || ' খাতে ' ||
      trim(to_char(new.amount, 'FM999999990.00')) ||
      ' টাকা খরচ যোগ হয়েছে (' ||
      to_char(new.entry_date, 'DD Mon YYYY') || ')।';
  else
    return new;
  end if;

  insert into public.mess_notifications (mess_id, user_id, kind, title, body)
  values (new.mess_id, null, v_kind, v_title, v_body);
  return new;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['meal_entries','bazar_entries','deposits','expenses']
  loop
    execute format('drop trigger if exists %I on public.%I',
      t || '_notify_insert', t);
    execute format(
      'create trigger %I after insert on public.%I
       for each row execute function public.notify_entry_insert()',
      t || '_notify_insert', t);
  end loop;
end $$;

-- 5. One member's expense share for a month (share-aware).
create or replace function public.expense_share_for(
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

-- 6. dashboard_summary: same return shape, share-aware my_cost.
create or replace function public.dashboard_summary(
  p_mess_id uuid,
  p_year int,
  p_month int
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_start date := make_date(p_year, p_month, 1);
  v_end date := (make_date(p_year, p_month, 1) + interval '1 month')::date;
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

  select count(*) into v_members from public.mess_members
  where mess_id = p_mess_id and status = 'active';

  select coalesce(sum(quantity),0) into v_total_meals
  from public.meal_entries
  where mess_id = p_mess_id and entry_date >= v_start and entry_date < v_end;

  select coalesce(sum(amount),0) into v_total_bazar
  from public.bazar_entries
  where mess_id = p_mess_id and entry_date >= v_start and entry_date < v_end;

  select coalesce(sum(amount),0) into v_total_deposits
  from public.deposits
  where mess_id = p_mess_id and entry_date >= v_start and entry_date < v_end;

  select coalesce(sum(amount),0) into v_total_expenses
  from public.expenses
  where mess_id = p_mess_id and entry_date >= v_start and entry_date < v_end;

  v_rate := case when v_total_meals > 0
                 then v_total_bazar / v_total_meals else 0 end;

  select coalesce(sum(quantity),0) into v_my_meals
  from public.meal_entries
  where mess_id = p_mess_id and user_id = auth.uid()
    and entry_date >= v_start and entry_date < v_end;

  select coalesce(sum(amount),0) into v_my_deposits
  from public.deposits
  where mess_id = p_mess_id and user_id = auth.uid()
    and entry_date >= v_start and entry_date < v_end;

  v_my_share := public.expense_share_for(
    p_mess_id, v_start, v_end, auth.uid());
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

-- 7. member_balances: same return shape, share-aware cost/balance.
create or replace function public.member_balances(
  p_mess_id uuid, p_year int, p_month int
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_start date := make_date(p_year, p_month, 1);
  v_end date := (make_date(p_year, p_month, 1) + interval '1 month')::date;
  v_total_meals numeric;
  v_total_bazar numeric;
  v_rate numeric;
  v_result jsonb;
begin
  if not public.is_mess_member(p_mess_id) then
    raise exception 'not_a_member';
  end if;
  select coalesce(sum(quantity),0) into v_total_meals
  from public.meal_entries
  where mess_id = p_mess_id and entry_date >= v_start and entry_date < v_end;
  select coalesce(sum(amount),0) into v_total_bazar
  from public.bazar_entries
  where mess_id = p_mess_id and entry_date >= v_start and entry_date < v_end;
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
        + public.expense_share_for(p_mess_id, v_start, v_end, mm.user_id),
        2) as cost,
      round(coalesce(d.deposits,0)
        - coalesce(m.meals,0) * v_rate
        - public.expense_share_for(p_mess_id, v_start, v_end, mm.user_id),
        2) as balance
    from public.mess_members mm
    left join public.profiles p on p.id = mm.user_id
    left join (
      select user_id, sum(quantity) as meals from public.meal_entries
      where mess_id = p_mess_id
        and entry_date >= v_start and entry_date < v_end
      group by user_id
    ) m on m.user_id = mm.user_id
    left join (
      select user_id, sum(amount) as deposits from public.deposits
      where mess_id = p_mess_id
        and entry_date >= v_start and entry_date < v_end
      group by user_id
    ) d on d.user_id = mm.user_id
    where mm.mess_id = p_mess_id and mm.status = 'active'
  ) t;
  return v_result;
end;
$$;

grant execute on function public.member_balances(uuid, int, int)
  to authenticated;

notify pgrst, 'reload schema';
