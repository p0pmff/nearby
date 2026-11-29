-- Removes the owner panel from an existing database. Safe to run more than once.
-- Run it in the Supabase SQL editor if you already ran 0001 before this change.

drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (private.ok() and (id = auth.uid() or private.is_friend(id)));

drop policy if exists friends_select on public.friends;
create policy friends_select on public.friends for select to authenticated
  using (private.ok() and (user_id = auth.uid() or friend_id = auth.uid()));

drop policy if exists places_select on public.places;
create policy places_select on public.places for select to authenticated
  using (private.ok() and user_id = auth.uid());

drop policy if exists locations_select on public.locations;
create policy locations_select on public.locations for select to authenticated
  using (private.ok() and (user_id = auth.uid() or private.sees(user_id)));
drop policy if exists locations_delete on public.locations;
revoke delete on public.locations from authenticated;

-- bans and broadcasts are now written from the Supabase dashboard only
drop policy if exists bans_select on public.bans;
drop policy if exists bans_insert on public.bans;
drop policy if exists bans_update on public.bans;
drop policy if exists bans_delete on public.bans;
create policy bans_select on public.bans for select to authenticated
  using (auth.uid() is not null and user_id = auth.uid());
revoke insert, update, delete on public.bans from authenticated;

drop policy if exists broadcasts_insert on public.broadcasts;
drop policy if exists broadcasts_delete on public.broadcasts;
revoke insert, delete on public.broadcasts from authenticated;

drop function if exists public.owner_overview();
drop function if exists private.is_owner();
