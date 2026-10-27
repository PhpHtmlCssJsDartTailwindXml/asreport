-- Las políticas abiertas del esquema inicial pasan a ser "solo admin" y se agregan las del resto.
-- Sitios y personal: todos ven y agregan; solo admin edita o borra.
alter policy "auth all" on public.sites rename to "admin todo";
alter policy "admin todo" on public.sites using (public.is_admin()) with check (public.is_admin());
create policy "ver" on public.sites for select to authenticated using (public.my_role() is not null);
create policy "agregar" on public.sites for insert to authenticated with check (public.my_role() is not null);

alter policy "auth all" on public.employees rename to "admin todo";
alter policy "admin todo" on public.employees using (public.is_admin()) with check (public.is_admin());
create policy "ver" on public.employees for select to authenticated using (public.my_role() is not null);
create policy "agregar" on public.employees for insert to authenticated with check (public.my_role() is not null);

-- Reportes: todos ven (la jornada nueva copia datos de la anterior); cada uno edita los suyos.
alter policy "auth all" on public.reports rename to "admin todo";
alter policy "admin todo" on public.reports using (public.is_admin()) with check (public.is_admin());
create policy "ver" on public.reports for select to authenticated using (public.my_role() is not null);
create policy "crear propios" on public.reports for insert to authenticated
  with check (public.my_role() is not null and created_by = auth.uid());
create policy "editar propios" on public.reports for update to authenticated
  using (created_by = auth.uid() and public.my_role() is not null)
  with check (created_by = auth.uid());
create policy "borrar propios" on public.reports for delete to authenticated
  using (created_by = auth.uid() and public.my_role() is not null);

alter policy "auth all" on public.report_staff rename to "editar";
alter policy "editar" on public.report_staff
  using (public.can_edit_report(report_id)) with check (public.can_edit_report(report_id));
create policy "ver" on public.report_staff for select to authenticated using (public.my_role() is not null);

alter policy "auth all" on public.report_photos rename to "editar";
alter policy "editar" on public.report_photos
  using (public.can_edit_report(report_id)) with check (public.can_edit_report(report_id));
create policy "ver" on public.report_photos for select to authenticated using (public.my_role() is not null);

-- Storage: activos leen y suben; reemplazar/borrar solo el dueño del archivo o un admin.
alter policy "auth read" on storage.objects
  using (bucket_id in ('fotos','reportes') and public.my_role() is not null);
alter policy "auth insert" on storage.objects
  with check (bucket_id in ('fotos','reportes') and public.my_role() is not null);
alter policy "auth update" on storage.objects
  using (bucket_id in ('fotos','reportes') and (public.is_admin() or owner_id = auth.uid()::text));
alter policy "auth delete" on storage.objects
  using (bucket_id in ('fotos','reportes') and (public.is_admin() or owner_id = auth.uid()::text));
