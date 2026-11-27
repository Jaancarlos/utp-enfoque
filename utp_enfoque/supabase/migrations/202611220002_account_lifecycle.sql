begin;
create table public.account_lifecycle (
  user_id uuid primary key references auth.users(id) on delete cascade,
  status text not null check (status in ('active','deactivated','pending_deletion')),
  request_id uuid,
  requested_at timestamptz,
  delete_after timestamptz,
  updated_at timestamptz not null default now(),
  check (status <> 'pending_deletion' or (request_id is not null and requested_at is not null and delete_after = requested_at + interval '30 days'))
);
alter table public.account_lifecycle enable row level security;
revoke all on public.account_lifecycle from public, anon, authenticated;

create function public.get_account_state() returns jsonb language plpgsql security definer set search_path='' as $$
declare caller uuid := auth.uid(); result jsonb;
begin
  if caller is null then raise exception 'Authentication required' using errcode='42501'; end if;
  if not exists(select 1 from auth.users where id=caller) then return jsonb_build_object('status','deleted'); end if;
  if not exists(select 1 from auth.sessions where id::text=auth.jwt()->>'session_id' and user_id=caller and (not_after is null or not_after>now())) then
    raise exception 'Session not available' using errcode='42501';
  end if;
  select to_jsonb(a) - 'user_id' into result from public.account_lifecycle a where a.user_id=caller;
  if result->>'status'='pending_deletion' then
    result := result || jsonb_build_object('can_cancel',(result->>'delete_after')::timestamptz > statement_timestamp());
  end if;
  return coalesce(result,jsonb_build_object('status','active'));
end; $$;
revoke all on function public.get_account_state() from public, anon, authenticated;
grant execute on function public.get_account_state() to authenticated;

create function public.change_account_state(p_action text) returns jsonb language plpgsql security definer set search_path='' as $$
declare caller uuid := auth.uid(); claims jsonb := auth.jwt(); current_state public.account_lifecycle; stamp timestamptz := statement_timestamp();
begin
  if caller is null then raise exception 'Authentication required' using errcode='42501'; end if;
  -- Lock the same row as the finalizer, so cancellation cannot race deletion.
  perform 1 from auth.users where id=caller for update;
  if not found then raise exception 'Account not available' using errcode='42501'; end if;
  if not exists(select 1 from auth.sessions where id::text=claims->>'session_id' and user_id=caller and (not_after is null or not_after>stamp)) then
    raise exception 'Session not available' using errcode='42501';
  end if;
  if p_action in ('request_deletion','deactivate') and (
    not exists(select 1 from auth.sessions where id::text=claims->>'session_id' and user_id=caller and created_at >= stamp-interval '5 minutes') or
    not exists(select 1 from jsonb_array_elements(coalesce(claims->'amr','[]'::jsonb)) m where m->>'method'='password' and (m->>'timestamp')::numeric between extract(epoch from stamp-interval '5 minutes') and extract(epoch from stamp+interval '30 seconds'))
  ) then raise exception 'Recent password authentication required' using errcode='42501'; end if;
  select * into current_state from public.account_lifecycle where user_id=caller;
  if current_state.status='pending_deletion' and current_state.delete_after<=stamp then
    raise exception 'Grace period ended' using errcode='P0001';
  end if;
  case p_action
    when 'request_deletion' then
      if current_state.status is distinct from 'pending_deletion' then
        insert into public.account_lifecycle(user_id,status,request_id,requested_at,delete_after)
        values(caller,'pending_deletion',gen_random_uuid(),stamp,stamp+interval '30 days')
        on conflict(user_id) do update set status=excluded.status,request_id=excluded.request_id,requested_at=excluded.requested_at,delete_after=excluded.delete_after,updated_at=stamp;
      end if;
    when 'cancel_deletion' then
      if current_state.status is distinct from 'pending_deletion' then raise exception 'No pending request' using errcode='P0001'; end if;
      update public.account_lifecycle set status='active',request_id=null,requested_at=null,delete_after=null,updated_at=stamp where user_id=caller;
    when 'deactivate' then
      if current_state.status='pending_deletion' then raise exception 'Cancel pending deletion first' using errcode='P0001'; end if;
      insert into public.account_lifecycle(user_id,status) values(caller,'deactivated') on conflict(user_id) do update set status='deactivated',updated_at=stamp;
    when 'reactivate' then
      if current_state.status is distinct from 'deactivated' then raise exception 'Account not deactivated' using errcode='P0001'; end if;
      update public.account_lifecycle set status='active',updated_at=stamp where user_id=caller;
    else raise exception 'Invalid action' using errcode='22023';
  end case;
  return public.get_account_state();
end; $$;
revoke all on function public.change_account_state(text) from public, anon, authenticated;
grant execute on function public.change_account_state(text) to authenticated;

-- The old APK must no longer bypass the grace period with an immediate delete.
create or replace function public.delete_own_account() returns boolean language plpgsql security definer set search_path='' as $$
begin raise exception 'Update the app to use the 30-day account deletion flow' using errcode='42501'; end; $$;

create function public.enfoque_account_active() returns boolean language sql stable security definer set search_path='' as $$
  select auth.uid() is not null and exists(select 1 from auth.users where id=auth.uid())
    and not exists(select 1 from public.account_lifecycle where user_id=auth.uid() and status<>'active');
$$;
revoke all on function public.enfoque_account_active() from public, anon, authenticated;
grant execute on function public.enfoque_account_active() to authenticated;
create policy "Active account required" on public.activities as restrictive for all to authenticated using ((select public.enfoque_account_active())) with check ((select public.enfoque_account_active()));
create policy "Active profile updates" on public.student_profiles as restrictive for update to authenticated using ((select public.enfoque_account_active())) with check ((select public.enfoque_account_active()));
create policy "Active profile creation" on public.student_profiles as restrictive for insert to authenticated with check ((select public.enfoque_account_active()));

-- Administrative finalizer, callable only by the database scheduler.
create function public.finalize_account_deletions() returns integer language plpgsql security definer set search_path='' as $$
declare target uuid; total integer:=0;
begin
  for target in select u.id from auth.users u join public.account_lifecycle a on a.user_id=u.id
    where a.status='pending_deletion' and a.delete_after<=statement_timestamp() for update of u skip locked
  loop
    delete from auth.users where id=target and exists(select 1 from public.account_lifecycle a where a.user_id=target and a.status='pending_deletion' and a.delete_after<=statement_timestamp());
    if found then total:=total+1; end if;
  end loop;
  return total;
end; $$;
revoke all on function public.finalize_account_deletions() from public, anon, authenticated;
create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('utp-enfoque-delete-expired-accounts','*/15 * * * *','select public.finalize_account_deletions();');
commit;
