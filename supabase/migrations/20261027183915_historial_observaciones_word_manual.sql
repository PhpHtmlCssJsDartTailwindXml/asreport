-- Observación vigente del admin al devolver un reporte (la ve el supervisor).
alter table public.reports add column review_note text
  check (review_note is null or length(review_note) <= 2000);
-- El Word oficial fue corregido a mano y subido (no es el generado por la app).
alter table public.reports add column doc_manual boolean not null default false;

-- Historial: lo escriben solo los triggers del servidor, nunca la app.
create table public.report_events (
  id bigint generated always as identity primary key,
  report_id uuid not null references public.reports(id) on delete cascade,
  user_id uuid references auth.users(id) on delete set null,
  action text not null check (action in (
    'creado', 'editado', 'enviado_revision', 'devuelto', 'aprobado',
    'enviado', 'vuelto_borrador', 'word_corregido')),
  note text,
  created_at timestamptz not null default now()
);
create index report_events_report_idx on public.report_events(report_id, created_at desc);
create index report_events_user_idx on public.report_events(user_id);
alter table public.report_events enable row level security;
create policy "ver" on public.report_events for select to authenticated
  using (public.my_role() is not null);

create or replace function public.log_report_event(rid uuid, act text, msg text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  -- Durante un borrado en cascada el reporte ya no existe: no se registra.
  if not exists (select 1 from public.reports where id = rid) then return; end if;
  if act = 'editado' then
    -- Varias ediciones seguidas de la misma persona cuentan como una.
    update public.report_events set created_at = now()
    where id = (
      select id from public.report_events
      where report_id = rid and action = 'editado' and user_id is not distinct from auth.uid()
        and created_at > now() - interval '30 minutes'
      order by created_at desc limit 1);
    if found then return; end if;
  end if;
  insert into public.report_events (report_id, user_id, action, note)
  values (rid, auth.uid(), act, msg);
end $$;
revoke execute on function public.log_report_event(uuid, text, text) from public, anon, authenticated;

create or replace function public.report_history_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    perform public.log_report_event(new.id, 'creado');
    return new;
  end if;
  if new.status is distinct from old.status then
    perform public.log_report_event(new.id, case
      when new.status = 'revision' then 'enviado_revision'
      when new.status = 'aprobado' then 'aprobado'
      when new.status = 'enviado' then 'enviado'
      when old.status in ('aprobado', 'enviado') then 'vuelto_borrador'
      else 'devuelto' end,
      case when new.status = 'borrador' then new.review_note end);
  end if;
  if new.doc_manual and (not old.doc_manual or new.doc_path is distinct from old.doc_path) then
    perform public.log_report_event(new.id, 'word_corregido');
  end if;
  if (new.version, new.specialty, new.start_at, new.end_at, new.description,
      new.observations, new.progress, new.site_id)
     is distinct from
     (old.version, old.specialty, old.start_at, old.end_at, old.description,
      old.observations, old.progress, old.site_id) then
    perform public.log_report_event(new.id, 'editado');
  end if;
  return new;
end $$;
revoke execute on function public.report_history_trigger() from public, anon, authenticated;
create trigger reports_history after insert or update on public.reports
  for each row execute function public.report_history_trigger();

-- Fotos, personal y avance también cuentan como edición del reporte.
create or replace function public.report_child_history_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.log_report_event(coalesce(new.report_id, old.report_id), 'editado');
  return null;
end $$;
revoke execute on function public.report_child_history_trigger() from public, anon, authenticated;
create trigger report_photos_history after insert or update or delete on public.report_photos
  for each row execute function public.report_child_history_trigger();
create trigger report_staff_history after insert or update or delete on public.report_staff
  for each row execute function public.report_child_history_trigger();
create trigger report_progress_history after insert or update or delete on public.report_progress
  for each row execute function public.report_child_history_trigger();

-- Reglas de estado: además, la observación solo la escribe un admin y se
-- limpia cuando el reporte avanza; el Word manual también queda bloqueado.
create or replace function public.check_report_status() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  locked boolean := old.status in ('aprobado', 'enviado');
  admin boolean := public.is_admin() or auth.uid() is null;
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
    new.progress is distinct from old.progress or
    new.doc_manual is distinct from old.doc_manual
  ) then
    raise exception 'El reporte está %; vuélvelo a borrador para editarlo', old.status;
  end if;

  if not admin then
    new.review_note = old.review_note;
    if locked then
      raise exception 'El reporte ya fue aprobado; solo un administrador puede volverlo a borrador';
    end if;
    if new.status in ('aprobado', 'enviado') then
      raise exception 'Solo un administrador puede aprobar o marcar como enviado';
    end if;
  else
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
    if locked and new.status = 'borrador' then
      new.pdf_path = null;
    end if;
  end if;

  -- La observación vale mientras el reporte está en borrador.
  if new.status <> 'borrador' and new.status is distinct from old.status then
    new.review_note = null;
  end if;
  return new;
end $$;
