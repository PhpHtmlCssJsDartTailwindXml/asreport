-- Contactos del cliente por sitio, para armar el correo de envío de reportes.
create or replace function public.valid_emails(list text[]) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(array_length(list, 1), 0) <= 20 and not exists (
    select 1 from unnest(list) e
    where length(e) > 254 or e !~ '^[A-Za-z0-9._%+''-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$')
$$;

alter table public.sites
  add column client_to text[] not null default '{}',
  add column client_cc text[] not null default '{}',
  add column client_greeting text not null default '',
  add constraint sites_client_to_valid check (public.valid_emails(client_to)),
  add constraint sites_client_cc_valid check (public.valid_emails(client_cc)),
  add constraint sites_client_greeting_len check (length(client_greeting) <= 80);

-- "Quedo atenta / atento a sus comentarios" en la firma del correo.
alter table public.profiles
  add column signoff text not null default 'atento' check (signoff in ('atenta', 'atento'));
update public.profiles set signoff = 'atenta' where email = 'galvarez@actionsoluciones.cl';
