-- Live data realtime: publish the tables open screens watch
-- so changes show instantly (no refresh, no re-enter):
-- bazar duty approve/reject, notices, notifications,
-- members, meal requests and entries. The app also polls
-- silently every few seconds as fallback, so this only
-- makes it truly instant. Idempotent; run once approved.
do $$
declare
  t text;
begin
  foreach t in array array[
    'bazar_duties',
    'mess_notices',
    'mess_notifications',
    'mess_members',
    'meal_requests',
    'meal_entries',
    'deposits',
    'bazar_entries',
    'expenses',
    'expense_shares',
    'accounting_periods',
    'messes'
  ]
  loop
    if to_regclass('public.' || t) is not null
       and not exists (
         select 1 from pg_publication_tables
         where pubname = 'supabase_realtime'
           and schemaname = 'public' and tablename = t
       ) then
      execute format(
        'alter publication supabase_realtime add table public.%I', t
      );
    end if;
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I replica identity full', t);
    end if;
  end loop;
end $$;
