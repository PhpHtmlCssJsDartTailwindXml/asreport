-- Avance por cantidad: una etapa puede medirse como "done de total" (ej. 5 de
-- 10 antenas). La app calcula percent a partir de la cantidad y lo guarda,
-- así el Word, el PDF y las versiones anteriores de la app siguen leyendo
-- percent. Si done y total son null, la etapa se mide por porcentaje.
alter table public.report_progress
  add column done int check (done >= 0),
  add column total int check (total > 0),
  add column unit text not null default '' check (length(unit) <= 20),
  add constraint report_progress_quantity check (
    (done is null and total is null)
    or (done is not null and total is not null and done <= total)
  );
