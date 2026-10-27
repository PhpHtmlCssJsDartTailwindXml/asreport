-- Toda cuenta nueva nace desactivada; la función admin-users la activa y le
-- fija el rol justo después de crearla. Un registro público por API queda
-- inactivo y sin acceso a nada (las políticas exigen perfil activo).
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, email, full_name, role, active)
  values (new.id, new.email, coalesce(new.raw_user_meta_data->>'full_name', ''), 'supervisor', false);
  return new;
end $$;
