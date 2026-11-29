-- Bug fixes. Run after 0001 and 0002. Safe to run more than once.

-- 1. In-app account deletion (everything that belongs to the account is deleted with it)
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  delete from auth.users where id = auth.uid();
end $$;
revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- 2. You can remove your own last location (used when you pause sharing or sign out)
drop policy if exists locations_delete on public.locations;
create policy locations_delete on public.locations for delete to authenticated
  using (private.ok() and user_id = auth.uid());
grant delete on public.locations to authenticated;

-- 3. Pausing sharing also hides your history from friends
create or replace function private.history_visible(p_uid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.sees(p_uid)
     and coalesce((select p.history_share and p.sharing from public.profiles p where p.id = p_uid), false);
$$;

-- 4. Location time comes from the server, so a wrong phone clock cannot skew "min ago"
create or replace function private.stamp_ts() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.ts := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  return new;
end $$;
drop trigger if exists locations_stamp on public.locations;
create trigger locations_stamp before insert or update on public.locations
  for each row execute function private.stamp_ts();

-- 5. Friends can no longer read your email (it lives in Authentication only)
alter table public.profiles drop column if exists email;
create or replace function public.ensure_profile() returns public.profiles
language plpgsql security definer set search_path = '' as $$
declare
  r public.profiles;
  u auth.users;
  i int;
begin
  perform private.assert_ok();
  select * into r from public.profiles where id = auth.uid();
  if found then return r; end if;
  select * into u from auth.users where id = auth.uid();
  for i in 1..10 loop
    begin
      insert into public.profiles (id, name, code, seen)
      values (
        auth.uid(),
        left(coalesce(nullif(u.raw_user_meta_data->>'full_name', ''), nullif(u.raw_user_meta_data->>'name', ''), 'Friend'), 30),
        'NB-' || private.seg() || '-' || private.seg(),
        (extract(epoch from now()) * 1000)::bigint
      ) returning * into r;
      return r;
    exception when unique_violation then
      select * into r from public.profiles where id = auth.uid();
      if found then return r; end if;
    end;
  end loop;
  raise exception 'Could not create profile';
end $$;

-- 6. Limit friend lookups to 30 per 10 minutes, and do not reveal which usernames exist
create table if not exists private.attempts (
  user_id uuid not null,
  ts timestamptz not null default now()
);
create index if not exists attempts_user_ts_idx on private.attempts (user_id, ts);

create or replace function private.throttle() returns void
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  delete from private.attempts where user_id = auth.uid() and ts < now() - interval '1 hour';
  insert into private.attempts (user_id) values (auth.uid());
  select count(*) into n from private.attempts where user_id = auth.uid() and ts > now() - interval '10 minutes';
  if n > 30 then raise exception 'Too many attempts, try again later'; end if;
end $$;

create or replace function public.add_friend_by_code(p_code text) returns void
language plpgsql security definer set search_path = '' as $$
declare other uuid;
begin
  perform private.assert_ok();
  perform private.throttle();
  select id into other from public.profiles where code = upper(trim(p_code));
  if other is null then raise exception 'Code not found'; end if;
  if other = auth.uid() then raise exception 'That is your own code'; end if;
  if exists (select 1 from public.friends where user_id = auth.uid() and friend_id = other) then
    raise exception 'Already friends';
  end if;
  insert into public.friends (user_id, friend_id) values (auth.uid(), other), (other, auth.uid())
    on conflict do nothing;
  delete from public.requests
    where (from_id = auth.uid() and to_id = other) or (from_id = other and to_id = auth.uid());
end $$;

create or replace function public.send_request(p_username text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  t public.profiles;
  me public.profiles;
  rev uuid;
begin
  perform private.assert_ok();
  perform private.throttle();
  select * into t from public.profiles where username = lower(ltrim(trim(p_username), '@'));
  if not found then raise exception 'Could not add that user'; end if;
  if t.id = auth.uid() then raise exception 'That is you'; end if;
  if exists (select 1 from public.friends where user_id = auth.uid() and friend_id = t.id) then
    raise exception 'Already friends';
  end if;
  select id into rev from public.requests where from_id = t.id and to_id = auth.uid();
  if rev is not null then
    insert into public.friends (user_id, friend_id) values (auth.uid(), t.id), (t.id, auth.uid())
      on conflict do nothing;
    delete from public.requests where id = rev;
    return jsonb_build_object('status', 'accepted', 'name', t.name);
  end if;
  if not t.discoverable then raise exception 'Could not add that user'; end if;
  select * into me from public.profiles where id = auth.uid();
  insert into public.requests (from_id, to_id, from_name, from_username, to_name, to_username)
  values (auth.uid(), t.id, me.name, me.username, t.name, t.username)
  on conflict (from_id, to_id) do nothing;
  return jsonb_build_object('status', 'sent', 'name', t.name);
end $$;
