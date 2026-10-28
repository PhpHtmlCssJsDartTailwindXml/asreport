-- Id del reporte a partir de la ruta 'reportes/<uuid>/archivo' (null si no calza).
create or replace function public.report_id_from_path(path text) returns uuid
language sql immutable set search_path = '' as $$
  select case when split_part(path, '/', 2) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then split_part(path, '/', 2)::uuid end
$$;

-- Bucket "reportes" (Word/PDF): subir o reemplazar solo quien puede editar ese
-- reporte, o un admin. El bucket "fotos" mantiene sus reglas.
alter policy "auth insert" on storage.objects
  with check (
    public.my_role() is not null and (
      bucket_id = 'fotos'
      or (bucket_id = 'reportes' and (
        public.is_admin() or public.can_edit_report(public.report_id_from_path(name))))
    )
  );
alter policy "auth update" on storage.objects
  using (
    (bucket_id = 'fotos' and (public.is_admin() or owner_id = auth.uid()::text))
    or (bucket_id = 'reportes' and (
      public.is_admin() or public.can_edit_report(public.report_id_from_path(name))))
  );
alter policy "auth delete" on storage.objects
  using (
    (bucket_id = 'fotos' and (public.is_admin() or owner_id = auth.uid()::text))
    or (bucket_id = 'reportes' and (
      public.is_admin() or public.can_edit_report(public.report_id_from_path(name))))
  );
