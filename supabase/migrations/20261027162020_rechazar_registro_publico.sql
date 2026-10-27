-- Segundo intento (reemplazado por cuentas_nacen_inactivas: GoTrue fija el rol después del insert).
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(new.raw_app_meta_data->>'role', '') not in ('admin', 'supervisor') then
    raise exception 'Registro deshabilitado: las cuentas las crea un administrador';
  end if;
  insert into public.profiles (id, email, full_name, role)
  values (new.id, new.email, coalesce(new.raw_user_meta_data->>'full_name', ''), new.raw_app_meta_data->>'role');
  return new;
end $$;
