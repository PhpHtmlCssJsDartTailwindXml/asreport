-- Especialidad de la jornada (un mismo sitio puede tener ambas). Solo se muestra en la portada.
alter table public.reports add column specialty text not null default 'RF'
  check (specialty in ('RF', 'OO.EE'));
