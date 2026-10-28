-- Nuevo paso: borrador -> revision -> aprobado (admin; habilita el PDF) -> enviado.
alter table public.reports drop constraint reports_status_check;
alter table public.reports add constraint reports_status_check
  check (status in ('borrador', 'revision', 'aprobado', 'enviado'));
alter table public.reports add column approved_at timestamptz;
alter table public.reports add column pdf_path text;

create or replace function public.check_report_status() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if public.is_admin() or auth.uid() is null then
    -- Fechas de aprobación y envío según el estado al que se llega.
    if new.status in ('aprobado', 'enviado') then
      if old.status not in ('aprobado', 'enviado') or new.approved_at is null then
        new.approved_at = coalesce(new.approved_at, now());
      end if;
    else
      new.approved_at = null;
    end if;
    if new.status = 'enviado' and old.status is distinct from 'enviado' then
      new.sent_at = now();
    elsif new.status <> 'enviado' then
      new.sent_at = null;
    end if;
    return new;
  end if;
  if old.status in ('aprobado', 'enviado') then
    raise exception 'El reporte ya fue aprobado; solo un administrador puede modificarlo';
  end if;
  if new.status in ('aprobado', 'enviado') then
    raise exception 'Solo un administrador puede aprobar o marcar como enviado';
  end if;
  return new;
end $$;

create or replace function public.can_edit_report(rid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_admin() or exists (
    select 1 from public.reports r
    where r.id = rid and r.created_by = auth.uid()
      and r.status not in ('aprobado', 'enviado')
      and public.my_role() is not null
  )
$$;
