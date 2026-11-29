-- Low battery alert level and in-app error reports. Run after 0001, 0002 and 0003. Safe to run more than once.

-- 1. Each person picks the battery level (0 = off) at which friends' low battery alerts fire
alter table public.profiles
  add column if not exists low_batt smallint not null default 0 check (low_batt between 0 and 50);
grant update (low_batt) on public.profiles to authenticated;

-- 2. The app reports crashes here (read them in Table Editor, client_errors). Clients can only insert.
create table if not exists public.client_errors (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles(id) on delete cascade,
  message text not null,
  stack text,
  version text,
  ts timestamptz not null default now()
);
alter table public.client_errors enable row level security;
revoke all on public.client_errors from anon, authenticated;
grant insert on public.client_errors to authenticated;
drop policy if exists client_errors_insert on public.client_errors;
create policy client_errors_insert on public.client_errors for insert to authenticated
  with check (user_id = auth.uid());
