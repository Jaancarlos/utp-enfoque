create table if not exists public.activities (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 1 and 60),
  course text not null,
  type text not null check (type in ('Tarea', 'Evaluación', 'Lectura')),
  priority text not null check (priority in ('Alta', 'Media', 'Baja')),
  due_at timestamptz not null,
  reminder_minutes integer not null default 0 check (reminder_minutes in (0, 30, 60, 120, 1440)),
  description text not null default '',
  completed boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists activities_user_due_idx on public.activities(user_id, due_at);
alter table public.activities enable row level security;
revoke all on table public.activities from anon;
revoke all on table public.activities from authenticated;
grant select, insert, update, delete on table public.activities to authenticated;

create policy "Read own activities" on public.activities for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Insert own activities" on public.activities for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Update own activities" on public.activities for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "Delete own activities" on public.activities for delete to authenticated
  using ((select auth.uid()) = user_id);
