-- La especialidad (RF / OO.EE) va solo en la portada del reporte; el cargo queda sin ella.
update public.employees
  set position = regexp_replace(position, '\s+(RF|OO\.?EE\.?)$', '', 'i')
  where position ~* '\s+(RF|OO\.?EE\.?)$';
alter table public.employees alter column position set default 'Técnico';
