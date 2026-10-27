-- Primer intento de bloquear el registro público (reemplazado por cuentas_nacen_inactivas).
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, email, full_name, role, active)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    case when new.raw_app_meta_data->>'role' = 'admin' then 'admin' else 'supervisor' end,
    new.raw_app_meta_data->>'role' in ('admin', 'supervisor')
  );
  return new;
end $$;
