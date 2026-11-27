-- All fixtures and any finalizer writes in this test are rolled back.
begin;
insert into auth.users(id,email,raw_user_meta_data) values
('ac230000-0000-4000-8000-000000000001','lifecycle-a@example.invalid','{}'),
('ac230000-0000-4000-8000-000000000002','lifecycle-b@example.invalid','{}');
insert into auth.sessions(id,user_id,created_at) values
('ac230000-0000-4000-8000-000000000011','ac230000-0000-4000-8000-000000000001',now()),
('ac230000-0000-4000-8000-000000000012','ac230000-0000-4000-8000-000000000002',now()-interval '1 hour');
insert into public.activities(id,user_id,title,course,type,priority,due_at) values
('ac230000-0000-4000-8000-000000000021','ac230000-0000-4000-8000-000000000001','Prueba A','IHM','Tarea','Alta',now()+interval '1 day'),
('ac230000-0000-4000-8000-000000000022','ac230000-0000-4000-8000-000000000002','Prueba B','IHM','Tarea','Alta',now()+interval '1 day');
do $$ begin
  if has_function_privilege('anon','public.change_account_state(text)','EXECUTE') or has_table_privilege('authenticated','public.account_lifecycle','UPDATE') or has_function_privilege('authenticated','public.finalize_account_deletions()','EXECUTE') then raise exception 'Excess privileges';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','',true);
select set_config('request.jwt.claims',jsonb_build_object('sub','ac230000-0000-4000-8000-000000000002','role','authenticated','session_id','ac230000-0000-4000-8000-000000000012','amr',jsonb_build_array(jsonb_build_object('method','password','timestamp',extract(epoch from now()))))::text,true);
do $$ begin
  begin perform public.change_account_state('request_deletion');raise exception 'Old session accepted';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','ac230000-0000-4000-8000-000000000001','role','authenticated','session_id','ac230000-0000-4000-8000-000000000011','amr',jsonb_build_array(jsonb_build_object('method','password','timestamp',extract(epoch from now()))))::text,true);
do $$ declare state jsonb; repeated jsonb; begin
  if public.get_account_state()->>'status'<>'active' then raise exception 'Initial state';end if;
  state:=public.change_account_state('deactivate');
  if state->>'status'<>'deactivated' or exists(select 1 from public.activities) then raise exception 'Deactivation or RLS failure';end if;
  begin
    insert into public.activities(id,user_id,title,course,type,priority,due_at) values(gen_random_uuid(),auth.uid(),'Forbidden','IHM','Tarea','Alta',now());
    raise exception 'Inactive write allowed';
  exception when insufficient_privilege then null;end;
  state:=public.change_account_state('reactivate');
  if state->>'status'<>'active' or (select count(*) from public.activities)<>1 then raise exception 'Reactivation lost data';end if;
  state:=public.change_account_state('request_deletion');
  repeated:=public.change_account_state('request_deletion');
  if state->>'status'<>'pending_deletion' or (state->>'delete_after')::timestamptz-(state->>'requested_at')::timestamptz<>interval '30 days' or state->>'request_id'<>repeated->>'request_id' then raise exception 'Grace period or idempotence failure';end if;
  if exists(select 1 from public.activities) then raise exception 'Pending account has access';end if;
  begin perform public.delete_own_account();raise exception 'Immediate deletion bypass';exception when insufficient_privilege then null;end;
  state:=public.change_account_state('cancel_deletion');
  if state->>'status'<>'active' or (select count(*) from public.activities)<>1 then raise exception 'Cancellation lost data';end if;
  perform public.change_account_state('request_deletion');
end $$;
reset role;
do $$ begin
  perform public.finalize_account_deletions();
  if not exists(select 1 from auth.users where id='ac230000-0000-4000-8000-000000000001') then raise exception 'Deleted before expiry';end if;
end $$;
update public.account_lifecycle set requested_at=now()-interval '31 days',delete_after=now()-interval '1 day' where user_id='ac230000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin
  if (public.get_account_state()->>'can_cancel')::boolean is distinct from false then raise exception 'Expired deadline not exposed';end if;
  begin perform public.change_account_state('cancel_deletion');raise exception 'Late cancellation accepted';exception when raise_exception then if sqlerrm='Late cancellation accepted' then raise;end if;end;
end $$;
reset role;
do $$ begin
  perform public.finalize_account_deletions();
  if exists(select 1 from auth.users where id='ac230000-0000-4000-8000-000000000001') or exists(select 1 from public.activities where user_id='ac230000-0000-4000-8000-000000000001') or exists(select 1 from public.account_lifecycle where user_id='ac230000-0000-4000-8000-000000000001') then raise exception 'Finalizer did not cascade';end if;
  if not exists(select 1 from auth.users where id='ac230000-0000-4000-8000-000000000002') or not exists(select 1 from public.activities where user_id='ac230000-0000-4000-8000-000000000002') then raise exception 'Other user affected';end if;
end $$;
rollback;
select '30 dias, reversion, desactivacion, RLS y borrado final correctos; prueba revertida' as resultado;
