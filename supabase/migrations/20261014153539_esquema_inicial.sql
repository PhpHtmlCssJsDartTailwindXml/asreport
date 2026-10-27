-- Sitios (se reutilizan entre jornadas)
create table public.sites (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  name text not null,
  address text not null default '',
  city text not null default '',
  client text not null default '',
  cover_photo_path text,
  created_at timestamptz not null default now(),
  unique (code)
);

-- Personal (nómina)
create table public.employees (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  rut text not null,
  position text not null default 'Técnico RF',
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (rut)
);

-- Reportes de jornada
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  site_id uuid not null references public.sites(id) on delete restrict,
  jornada int not null check (jornada > 0),
  version text not null default '1.0',
  start_at timestamptz not null,
  end_at timestamptz not null,
  description text not null default '',
  observations text not null default '',
  progress int check (progress between 0 and 100),
  status text not null default 'borrador' check (status in ('borrador','finalizado')),
  pdf_path text,
  created_by uuid references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (site_id, jornada)
);
create index reports_site_idx on public.reports(site_id);
create index reports_created_by_idx on public.reports(created_by);

create table public.report_staff (
  report_id uuid not null references public.reports(id) on delete cascade,
  employee_id uuid not null references public.employees(id) on delete restrict,
  sort_order int not null default 0,
  primary key (report_id, employee_id)
);
create index report_staff_employee_idx on public.report_staff(employee_id);

create table public.report_photos (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  section text not null check (section in ('avance','diagrama','documentacion','personal')),
  caption text not null default '',
  sort_order int not null default 0,
  storage_path text not null,
  created_at timestamptz not null default now()
);
create index report_photos_report_idx on public.report_photos(report_id, section, sort_order);

create or replace function public.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin new.updated_at = now(); return new; end $$;
create trigger reports_touch before update on public.reports
  for each row execute function public.touch_updated_at();

-- RLS: app interna; cualquier usuario autenticado de la empresa puede leer y escribir.
alter table public.sites enable row level security;
alter table public.employees enable row level security;
alter table public.reports enable row level security;
alter table public.report_staff enable row level security;
alter table public.report_photos enable row level security;

create policy "auth all" on public.sites for all to authenticated using (true) with check (true);
create policy "auth all" on public.employees for all to authenticated using (true) with check (true);
create policy "auth all" on public.reports for all to authenticated using (true) with check (true);
create policy "auth all" on public.report_staff for all to authenticated using (true) with check (true);
create policy "auth all" on public.report_photos for all to authenticated using (true) with check (true);

-- Storage: fotos y PDFs generados (privados)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', false, 15728640, array['image/jpeg','image/png','image/webp']),
       ('reportes', 'reportes', false, 52428800, array['application/pdf'])
on conflict (id) do nothing;

create policy "auth read" on storage.objects for select to authenticated
  using (bucket_id in ('fotos','reportes'));
create policy "auth insert" on storage.objects for insert to authenticated
  with check (bucket_id in ('fotos','reportes'));
create policy "auth update" on storage.objects for update to authenticated
  using (bucket_id in ('fotos','reportes'));
create policy "auth delete" on storage.objects for delete to authenticated
  using (bucket_id in ('fotos','reportes'));
