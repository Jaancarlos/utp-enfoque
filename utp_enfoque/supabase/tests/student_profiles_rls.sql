-- Execute in the SQL editor as postgres. All fixtures are rolled back.
begin;
insert into auth.users(id, email, raw_user_meta_data) values
('4b47128a-0287-48cd-ad89-655075d8a101', 'profile-test-a@example.invalid', '{"profile_version":1,"first_name":"Prueba","last_name":"Uno","student_code":"U90000001","campus":"Lima Centro","career":"Ingeniería de Sistemas","terms_accepted_at":"2026-11-20T00:00:00Z"}'),
('4b47128a-0287-48cd-ad89-655075d8a102', 'profile-test-b@example.invalid', '{"profile_version":1,"first_name":"Prueba","last_name":"Dos","student_code":"U90000002","campus":"Lima Norte","career":"Ingeniería Industrial","terms_accepted_at":"2026-11-20T00:00:00Z"}'),
('4b47128a-0287-48cd-ad89-655075d8a103', 'profile-test-legacy@example.invalid', '{}');
do $$ begin
  if (select count(*) from public.student_profiles where id in ('4b47128a-0287-48cd-ad89-655075d8a101','4b47128a-0287-48cd-ad89-655075d8a102')) <> 2 then
    raise exception 'El trigger no creo los perfiles';
  end if;
  if exists(select 1 from public.student_profiles where id='4b47128a-0287-48cd-ad89-655075d8a103') then
    raise exception 'Una cuenta anterior no debe recibir datos inventados';
  end if;
  if has_table_privilege('anon','public.student_profiles','SELECT') then
    raise exception 'El perfil permite acceso sin sesion';
  end if;
end $$;
set local role authenticated;
set local request.jwt.claim.sub = '4b47128a-0287-48cd-ad89-655075d8a101';
do $$ declare n integer; begin
  if (select count(*) from public.student_profiles) <> 1 then raise exception 'RLS lectura A fallo'; end if;
  update public.student_profiles set first_name='No permitido' where id='4b47128a-0287-48cd-ad89-655075d8a102';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'RLS actualizacion ajena fallo'; end if;
  update public.student_profiles set campus='Trujillo' where id='4b47128a-0287-48cd-ad89-655075d8a101';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'Actualizacion propia fallo'; end if;
  begin
    insert into public.student_profiles(id,first_name,last_name,student_code,campus,career,terms_accepted_at)
    values ('4b47128a-0287-48cd-ad89-655075d8a103','No','Permitido','U90000003','Trujillo','Derecho',now());
    raise exception 'RLS insercion ajena fallo';
  exception when insufficient_privilege then null;
  end;
end $$;
set local request.jwt.claim.sub = '4b47128a-0287-48cd-ad89-655075d8a102';
do $$ begin
  if (select count(*) from public.student_profiles) <> 1 or not exists(select 1 from public.student_profiles where last_name='Dos' and first_name='Prueba') then
    raise exception 'RLS lectura B fallo';
  end if;
end $$;
set local request.jwt.claim.sub = '4b47128a-0287-48cd-ad89-655075d8a103';
insert into public.student_profiles(id,first_name,last_name,student_code,campus,career,terms_accepted_at)
values ('4b47128a-0287-48cd-ad89-655075d8a103','Cuenta','Anterior','U90000003','Trujillo','Derecho',now());
do $$ begin
  if (select count(*) from public.student_profiles) <> 1 then raise exception 'Completar perfil anterior fallo'; end if;
end $$;
reset role;
rollback;
select 'Perfiles: trigger, privacidad y cuenta anterior correctos; prueba revertida' as resultado;
