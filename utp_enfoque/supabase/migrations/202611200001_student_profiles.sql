begin;

create table public.student_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  first_name text not null check (char_length(trim(first_name)) between 1 and 80),
  last_name text not null check (char_length(trim(last_name)) between 1 and 80),
  student_code text not null check (student_code ~ '^U[0-9]{8}$'),
  campus text not null check (campus in ('Lima Centro', 'Lima Norte', 'Lima Sur', 'Arequipa', 'Trujillo')),
  career text not null check (career in ('Ingeniería de Sistemas', 'Ingeniería Industrial', 'Administración de Empresas', 'Contabilidad', 'Derecho')),
  terms_accepted_at timestamptz not null,
  created_at timestamptz not null default now()
);
alter table public.student_profiles enable row level security;
revoke all on public.student_profiles from anon, authenticated;
grant select, insert, update on public.student_profiles to authenticated;
create policy "Read own student profile" on public.student_profiles for select to authenticated
  using ((select auth.uid()) = id);
create policy "Insert own student profile" on public.student_profiles for insert to authenticated
  with check ((select auth.uid()) = id);
create policy "Update own student profile" on public.student_profiles for update to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

-- Keep existing accounts compatible. Complete profiles are created atomically
-- with new signups; earlier accounts can fill their own profile from the app.
create function public.create_student_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.raw_user_meta_data ->> 'profile_version' = '1' then
    insert into public.student_profiles(id, first_name, last_name, student_code, campus, career, terms_accepted_at)
    values (
      new.id,
      trim(new.raw_user_meta_data ->> 'first_name'),
      trim(new.raw_user_meta_data ->> 'last_name'),
      upper(trim(new.raw_user_meta_data ->> 'student_code')),
      new.raw_user_meta_data ->> 'campus',
      new.raw_user_meta_data ->> 'career',
      (new.raw_user_meta_data ->> 'terms_accepted_at')::timestamptz
    );
  end if;
  return new;
end;
$$;
revoke all on function public.create_student_profile() from public, anon, authenticated;
create trigger on_enfoque_student_signup after insert on auth.users
  for each row execute function public.create_student_profile();

commit;
