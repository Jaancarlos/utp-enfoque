begin;

-- Called only after password reauthentication with a separate in-memory client.
-- No target ID parameter: the signed JWT always determines the account.
create or replace function public.delete_own_account()
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  claims jsonb := auth.jwt();
  deleted_count integer;
begin
  if caller is null or coalesce(claims ->> 'role', '') <> 'authenticated' then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  -- A refreshed JWT alone is insufficient. Check the actual session and the
  -- signed password AMR timestamp; stale/revoked/recovery sessions are rejected.
  if not exists (
    select 1 from auth.sessions s
    where s.id::text = claims ->> 'session_id' and s.user_id = caller
      and s.created_at >= statement_timestamp() - interval '5 minutes'
      and (s.not_after is null or s.not_after > statement_timestamp())
  ) or not exists (
    select 1 from jsonb_array_elements(coalesce(claims -> 'amr', '[]'::jsonb)) m
    where m ->> 'method' = 'password'
      and (m ->> 'timestamp')::numeric >= extract(epoch from statement_timestamp() - interval '5 minutes')
      and (m ->> 'timestamp')::numeric <= extract(epoch from statement_timestamp() + interval '30 seconds')
  ) then
    raise exception 'Recent password authentication required' using errcode = '42501';
  end if;

  -- Existing foreign keys remove the profile, activities, identities and sessions
  -- atomically. This app does not store files in Supabase Storage.
  delete from auth.users where id = caller;
  get diagnostics deleted_count = row_count;
  if deleted_count <> 1 then
    raise exception 'Account not available' using errcode = '42501';
  end if;
  return true;
end;
$$;
revoke all on function public.delete_own_account() from public, anon, authenticated;
grant execute on function public.delete_own_account() to authenticated;

commit;
