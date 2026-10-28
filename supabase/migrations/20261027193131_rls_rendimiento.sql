-- Rendimiento: auth.uid() se evalúa una vez por consulta y no por cada fila.
alter policy "crear propios" on public.reports
  with check (public.my_role() is not null and created_by = (select auth.uid()));
alter policy "editar propios" on public.reports
  using (created_by = (select auth.uid()) and public.my_role() is not null)
  with check (created_by = (select auth.uid()));
alter policy "borrar propios" on public.reports
  using (created_by = (select auth.uid()) and public.my_role() is not null);
