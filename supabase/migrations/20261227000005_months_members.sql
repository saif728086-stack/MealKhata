-- মিল আড্ডা — month locking, member management, member balances
-- 2026-12-27. Roles stay manager/member (Rayhan's rule, no owner).

create table if not exists public.accounting_months (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  year int not null,
  month int not null check (month between 1 and 12),
  status text not null default 'open' check (status in ('open','closed')),
  closed_by uuid references auth.users(id),
  closed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (mess_id, year, month)
);

alter table public.accounting_months enable row level security;

drop policy if exists "accounting_months: read by members"
  on public.accounting_months;
create policy "accounting_months: read by members"
  on public.accounting_months for select
  using (public.is_mess_member(mess_id));

grant select on public.accounting_months to authenticated;

-- Locked month rejects entry writes (insert/update/delete).
create or replace function public.prevent_locked_month_write()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_date date := coalesce(new.entry_date, old.entry_date);
  v_mess uuid := coalesce(new.mess_id, old.mess_id);
begin
  if exists (
    select 1 from public.accounting_months
    where mess_id = v_mess
      and year = extract(year from v_date)::int
      and month = extract(month from v_date)::int
      and status = 'closed'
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
      t || '_locked_guard', t);
    execute format(
      'create trigger %I before insert or update or delete on public.%I
       for each row execute function public.prevent_locked_month_write()',
      t || '_locked_guard', t);
  end loop;
end $$;

create or replace function public.set_month_status(
  p_mess_id uuid, p_year int, p_month int, p_status text
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
begin
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  if p_status not in ('open','closed') then
    raise exception 'invalid_status';
  end if;
  insert into public.accounting_months
    (mess_id, year, month, status, closed_by, closed_at)
  values (
    p_mess_id, p_year, p_month, p_status,
    case when p_status = 'closed' then auth.uid() end,
    case when p_status = 'closed' then now() end
  )
  on conflict (mess_id, year, month) do update
    set status = excluded.status,
        closed_by = excluded.closed_by,
        closed_at = excluded.closed_at;
  return jsonb_build_object('status', p_status);
end;
$$;

grant execute on function public.set_month_status(uuid, int, int, text)
  to authenticated;

create or replace function public.remove_member(
  p_mess_id uuid, p_user_id uuid
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
begin
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'cannot_remove_self';
  end if;
  update public.mess_members set status = 'removed'
  where mess_id = p_mess_id and user_id = p_user_id and status = 'active';
  if not found then
    raise exception 'member_not_found';
  end if;
  return jsonb_build_object('removed', true);
end;
$$;

grant execute on function public.remove_member(uuid, uuid) to authenticated;

create or replace function public.set_member_role(
  p_mess_id uuid, p_user_id uuid, p_role text
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
begin
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  if p_role not in ('manager','member') then
    raise exception 'invalid_role';
  end if;
  update public.mess_members set role = p_role
  where mess_id = p_mess_id and user_id = p_user_id and status = 'active';
  if not found then
    raise exception 'member_not_found';
  end if;
  return jsonb_build_object('role', p_role);
end;
$$;

grant execute on function public.set_member_role(uuid, uuid, text)
  to authenticated;

-- Per-member monthly breakdown for the report screen.
create or replace function public.member_balances(
  p_mess_id uuid, p_year int, p_month int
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
  v_total_expenses numeric;
  v_rate numeric;
  v_share numeric;
  v_result jsonb;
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
  select coalesce(sum(amount),0) into v_total_expenses
  from public.expenses
  where mess_id = p_mess_id and entry_date >= v_start and entry_date < v_end;
  v_rate := case when v_total_meals > 0
                 then v_total_bazar / v_total_meals else 0 end;
  v_share := case when v_members > 0
                  then v_total_expenses / v_members else 0 end;

  select coalesce(jsonb_agg(row_to_json(t) order by t.name), '[]'::jsonb)
  into v_result
  from (
    select
      mm.user_id,
      coalesce(p.full_name, '') as name,
      mm.role,
      coalesce(m.meals, 0) as meals,
      coalesce(d.deposits, 0) as deposits,
      round(coalesce(m.meals,0) * v_rate + v_share, 2) as cost,
      round(coalesce(d.deposits,0)
            - coalesce(m.meals,0) * v_rate - v_share, 2) as balance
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
