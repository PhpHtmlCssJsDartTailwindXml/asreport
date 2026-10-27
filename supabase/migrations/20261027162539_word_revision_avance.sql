-- Estados: borrador (en terreno) -> revision (Word generado, listo para revisar) -> enviado (al cliente).
alter table public.reports drop constraint reports_status_check;
update public.reports set status = 'revision' where status = 'finalizado';
alter table public.reports add constraint reports_status_check
  check (status in ('borrador', 'revision', 'enviado'));
alter table public.reports rename column pdf_path to doc_path;
alter table public.reports add column sent_at timestamptz;

-- Solo un admin marca "enviado" o modifica un reporte ya enviado.
create or replace function public.check_report_status() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if public.is_admin() or auth.uid() is null then
    if new.status = 'enviado' and old.status is distinct from 'enviado' then
      new.sent_at = now();
    elsif new.status <> 'enviado' then
      new.sent_at = null;
    end if;
    return new;
  end if;
  if old.status = 'enviado' then
    raise exception 'El reporte ya fue enviado al cliente; solo un administrador puede modificarlo';
  end if;
  if new.status = 'enviado' then
    raise exception 'Solo un administrador puede marcar el reporte como enviado';
  end if;
  return new;
end $$;
revoke execute on function public.check_report_status() from public, anon, authenticated;
create trigger reports_check_status before update on public.reports
  for each row execute function public.check_report_status();

-- Fotos, personal y avance de un reporte enviado tampoco los toca un supervisor.
create or replace function public.can_edit_report(rid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_admin() or exists (
    select 1 from public.reports r
    where r.id = rid and r.created_by = auth.uid() and r.status <> 'enviado'
      and public.my_role() is not null
  )
$$;

-- Avance por etapas (Visita Inicial, Instalación de BBU, ...). reports.progress es el TOTAL.
create table public.report_progress (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  sort_order int not null default 0,
  name text not null,
  percent int not null default 0 check (percent between 0 and 100)
);
create index report_progress_report_idx on public.report_progress(report_id, sort_order);
alter table public.report_progress enable row level security;
create policy "ver" on public.report_progress for select to authenticated using (public.my_role() is not null);
create policy "editar" on public.report_progress for all to authenticated
  using (public.can_edit_report(report_id)) with check (public.can_edit_report(report_id));

-- El bucket de reportes ahora guarda Word (y PDF por compatibilidad).
update storage.buckets
  set allowed_mime_types = array['application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document']
  where id = 'reportes';
