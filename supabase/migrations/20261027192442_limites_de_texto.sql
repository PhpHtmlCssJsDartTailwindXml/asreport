-- Límites de largo: evitan abusos (textos gigantes) y que se rompa el Word/PDF.
alter table public.sites
  add constraint sites_code_len check (length(code) between 1 and 30),
  add constraint sites_name_len check (length(name) between 1 and 200),
  add constraint sites_address_len check (length(address) <= 300),
  add constraint sites_city_len check (length(city) <= 100),
  add constraint sites_client_len check (length(client) <= 100);
alter table public.employees
  add constraint employees_name_len check (length(full_name) between 1 and 150),
  add constraint employees_rut_len check (length(rut) between 3 and 15),
  add constraint employees_position_len check (length(position) <= 60);
alter table public.reports
  add constraint reports_version_len check (length(version) <= 20),
  add constraint reports_description_len check (length(description) <= 20000),
  add constraint reports_observations_len check (length(observations) <= 20000),
  add constraint reports_dates_order check (end_at >= start_at);
alter table public.report_photos
  add constraint report_photos_caption_len check (length(caption) <= 300);
alter table public.report_progress
  add constraint report_progress_name_len check (length(name) between 1 and 150);
alter table public.profiles
  add constraint profiles_name_len check (length(full_name) <= 150);
