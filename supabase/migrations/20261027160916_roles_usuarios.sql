-- Roles: admin (gestiona todo y los usuarios) y supervisor (crea y edita sus reportes).
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  full_name text not null default '',
  role text not null default 'supervisor' check (role in ('admin','supervisor')),
  active boolean not null default true,
  must_change_password boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;

-- Cada usuario nuevo de auth recibe su perfil. El rol viene de app_metadata
-- (solo lo fija el servidor), nunca de lo que mande el cliente.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, email, full_name, role)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    case when new.raw_app_meta_data->>'role' = 'admin' then 'admin' else 'supervisor' end
  );
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Rol del usuario actual; null si no tiene perfil o está desactivado.
create or replace function public.my_role() returns text
language sql stable security definer set search_path = '' as $$
  select role from public.profiles where id = auth.uid() and active
$$;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(public.my_role() = 'admin', false)
$$;

-- Marca que el usuario ya cambió su contraseña temporal.
create or replace function public.password_changed() returns void
language sql security definer set search_path = '' as $$
  update public.profiles set must_change_password = false where id = auth.uid()
$$;

create or replace function public.can_edit_report(rid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_admin() or exists (
    select 1 from public.reports r
    where r.id = rid and r.created_by = auth.uid() and public.my_role() is not null
  )
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.my_role() from public, anon;
revoke execute on function public.is_admin() from public, anon;
revoke execute on function public.password_changed() from public, anon;
revoke execute on function public.can_edit_report(uuid) from public, anon;

-- Todos los activos ven la lista de perfiles; los cambios los hace la función admin-users.
create policy "ver perfiles" on public.profiles for select to authenticated
  using (public.my_role() is not null);
