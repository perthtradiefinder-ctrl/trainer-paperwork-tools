-- Dustin & Diesel — Stages 1–3 final foreign-key coverage.
create index if not exists idx_sites_organisation_id on public.sites(organisation_id);
