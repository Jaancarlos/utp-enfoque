-- SQL Editor postgres only. Uses disposable fixtures inside a rollback.
begin;
insert into auth.users(id, email, raw_user_meta_data) values
('dc220000-0000-4000-8000-000000000001','delete-a@example.invalid','{}'),
('dc220000-0000-4000-8000-000000000002','delete-b@example.invalid','{}');
insert into public.student_profiles(id,first_name,last_name,student_code,campus,career,terms_accepted_at) values
('dc220000-0000-4000-8000-000000000001','Prueba','Uno','U90000001','Lima Centro','Derecho',now()),
('dc220000-0000-4000-8000-000000000002','Prueba','Dos','U90000002','Lima Centro','Derecho',now());
insert into public.activities(id,user_id,title,course,type,priority,due_at) values
('dc220000-0000-4000-8000-000000000011','dc220000-0000-4000-8000-000000000001','Prueba A','IHM','Tarea','Alta',now()+interval '1 day'),
('dc220000-0000-4000-8000-000000000012','dc220000-0000-4000-8000-000000000002','Prueba B','IHM','Tarea','Alta',now()+interval '1 day');
insert into auth.sessions(id,user_id,created_at) values
('dc220000-0000-4000-8000-000000000021','dc220000-0000-4000-8000-000000000001',now()),
('dc220000-0000-4000-8000-000000000022','dc220000-0000-4000-8000-000000000002',now()-interval '1 hour');
do $$ begin
  if has_function_privilege('anon','public.delete_own_account()','EXECUTE') then raise exception 'Anonymous execution allowed'; end if;
  if not has_function_privilege('authenticated','public.delete_own_account()','EXECUTE') then raise exception 'Authenticated execution missing'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claims',jsonb_build_object('sub','dc220000-0000-4000-8000-000000000002','role','authenticated','session_id','dc220000-0000-4000-8000-000000000022','amr',jsonb_build_array(jsonb_build_object('method','password','timestamp',extract(epoch from now()))))::text,true);
do $$ begin
  begin perform public.delete_own_account(); raise exception 'Old session accepted'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','dc220000-0000-4000-8000-000000000001','role','authenticated','session_id','dc220000-0000-4000-8000-000000000021','amr',jsonb_build_array(jsonb_build_object('method','recovery','timestamp',extract(epoch from now()))))::text,true);
do $$ begin
  begin perform public.delete_own_account(); raise exception 'Recovery session accepted'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','dc220000-0000-4000-8000-000000000001','role','authenticated','session_id','dc220000-0000-4000-8000-000000000022','amr',jsonb_build_array(jsonb_build_object('method','password','timestamp',extract(epoch from now()))))::text,true);
do $$ begin
  begin perform public.delete_own_account(); raise exception 'Different owner session accepted'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','dc220000-0000-4000-8000-000000000001','role','authenticated','session_id','dc220000-0000-4000-8000-000000000021','amr',jsonb_build_array(jsonb_build_object('method','password','timestamp',extract(epoch from now()-interval '1 hour'))))::text,true);
do $$ begin
  begin perform public.delete_own_account(); raise exception 'Stale password accepted'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','dc220000-0000-4000-8000-000000000001','role','authenticated','session_id','dc220000-0000-4000-8000-000000000021','amr',jsonb_build_array(jsonb_build_object('method','password','timestamp',extract(epoch from now()))))::text,true);
select public.delete_own_account();
reset role;
do $$ begin
  if exists(select 1 from auth.users where id='dc220000-0000-4000-8000-000000000001')
    or exists(select 1 from public.student_profiles where id='dc220000-0000-4000-8000-000000000001')
    or exists(select 1 from public.activities where user_id='dc220000-0000-4000-8000-000000000001')
    or exists(select 1 from auth.sessions where user_id='dc220000-0000-4000-8000-000000000001') then
    raise exception 'Own data did not cascade';
  end if;
  if not exists(select 1 from auth.users where id='dc220000-0000-4000-8000-000000000002')
    or not exists(select 1 from public.student_profiles where id='dc220000-0000-4000-8000-000000000002')
    or not exists(select 1 from public.activities where user_id='dc220000-0000-4000-8000-000000000002') then
    raise exception 'Other account affected';
  end if;
end $$;
rollback;
select 'Eliminacion propia y aislamiento correctos; todos los datos de prueba revertidos' as resultado;
