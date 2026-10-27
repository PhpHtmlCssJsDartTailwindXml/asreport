-- Un reporte aprobado o enviado no se edita (ni siquiera un admin) hasta que
-- vuelva a borrador. Solo se permite cambiar su estado y los archivos guardados.
create or replace function public.check_report_status() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  locked boolean := old.status in ('aprobado', 'enviado');
begin
  if locked and (
    new.site_id is distinct from old.site_id or
    new.jornada is distinct from old.jornada or
    new.version is distinct from old.version or
    new.specialty is distinct from old.specialty or
    new.start_at is distinct from old.start_at or
    new.end_at is distinct from old.end_at or
    new.description is distinct from old.description or
    new.observations is distinct from old.observations or
    new.progress is distinct from old.progress
  ) then
    raise exception 'El reporte está %; vuélvelo a borrador para editarlo', old.status;
  end if;

  if public.is_admin() or auth.uid() is null then
    if new.status in ('aprobado', 'enviado') then
      new.approved_at = coalesce(new.approved_at, now());
    else
      new.approved_at = null;
    end if;
    if new.status = 'enviado' and old.status is distinct from 'enviado' then
      new.sent_at = now();
    elsif new.status <> 'enviado' then
      new.sent_at = null;
    end if;
    -- Al volver a borrador, el PDF aprobado deja de valer.
    if locked and new.status = 'borrador' then
      new.pdf_path = null;
    end if;
    return new;
  end if;

  if locked then
    raise exception 'El reporte ya fue aprobado; solo un administrador puede volverlo a borrador';
  end if;
  if new.status in ('aprobado', 'enviado') then
    raise exception 'Solo un administrador puede aprobar o marcar como enviado';
  end if;
  return new;
end $$;

-- Fotos, personal y avance: nadie los toca mientras esté aprobado o enviado.
create or replace function public.can_edit_report(rid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.reports r
    where r.id = rid
      and r.status not in ('aprobado', 'enviado')
      and (public.is_admin() or (r.created_by = auth.uid() and public.my_role() is not null))
  )
$$;

-- Tampoco se elimina un reporte aprobado o enviado.
create or replace function public.prevent_locked_report_delete() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if old.status in ('aprobado', 'enviado') then
    raise exception 'El reporte está %; vuélvelo a borrador para eliminarlo', old.status;
  end if;
  return old;
end $$;
revoke execute on function public.prevent_locked_report_delete() from public, anon, authenticated;
create trigger reports_prevent_locked_delete before delete on public.reports
  for each row execute function public.prevent_locked_report_delete();
