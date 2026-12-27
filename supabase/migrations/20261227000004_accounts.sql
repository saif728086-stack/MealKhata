-- মিল আড্ডা (Mil Adda) — accounts: meals, bazar, deposits, expenses
-- 2026-12-27. Blueprint financial rules:
-- meal rate = total bazar / total meals (0 when no meals)
-- member balance = deposits - meal cost - shared expense share

create table if not exists public.meal_entries (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  entry_date date not null default current_date,
  quantity numeric(6,2) not null check (quantity > 0 and quantity <= 10),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.bazar_entries (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  buyer_id uuid references auth.users(id) on delete set null,
  entry_date date not null default current_date,
  amount numeric(12,2) not null check (amount > 0),
  note text,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.deposits (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  entry_date date not null default current_date,
  amount numeric(12,2) not null check (amount > 0),
  note text,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  entry_date date not null default current_date,
  amount numeric(12,2) not null check (amount > 0),
  category text not null default 'অন্যান্য',
  note text,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists meal_entries_mess_date_idx
  on public.meal_entries (mess_id, entry_date);
create index if not exists bazar_entries_mess_date_idx
  on public.bazar_entries (mess_id, entry_date);
create index if not exists deposits_mess_date_idx
  on public.deposits (mess_id, entry_date);
create index if not exists expenses_mess_date_idx
  on public.expenses (mess_id, entry_date);

alter table public.meal_entries enable row level security;
alter table public.bazar_entries enable row level security;
alter table public.deposits enable row level security;
alter table public.expenses enable row level security;

-- Members read their mess records; only managers write.
do $$
declare t text;
begin
  foreach t in array array['meal_entries','bazar_entries','deposits','expenses']
  loop
    execute format('drop policy if exists "%s: read by members" on public.%I', t, t);
    execute format(
      'create policy "%s: read by members" on public.%I for select
       using (public.is_mess_member(mess_id))', t, t);
    execute format('drop policy if exists "%s: write by manager" on public.%I', t, t);
    execute format(
      'create policy "%s: write by manager" on public.%I for all
       using (public.mess_role_of(mess_id) = ''manager'')
       with check (public.mess_role_of(mess_id) = ''manager'')', t, t);
  end loop;
end $$;

grant select, insert, update, delete
  on public.meal_entries, public.bazar_entries,
     public.deposits, public.expenses
  to authenticated;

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

  v_my_share := case when v_members > 0
                     then v_total_expenses / v_members else 0 end;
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

notify pgrst, 'reload schema';
