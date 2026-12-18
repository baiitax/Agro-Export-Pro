-- AgroExport Finder Pro, PostgreSQL 17 / Supabase
create extension if not exists pgcrypto with schema extensions;
create extension if not exists supabase_vault with schema vault;
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

create table if not exists public.commodities (
  hs6_code text primary key check (hs6_code ~ '^[0-9]{6}$'),
  hs10_codes jsonb not null default '[]'::jsonb,
  name text not null,
  category text not null default 'Agriculture',
  eudr_in_scope boolean not null default false,
  eudr_effective_date date,
  standard_specs jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create table if not exists public.countries (
  m49_code text primary key check (m49_code ~ '^[0-9]{3,4}$'),
  iso2 char(2) not null unique,
  iso3 char(3) not null,
  name text not null,
  region text,
  opencorporates_code text
);
create table if not exists public.market_demand (
  id uuid primary key default gen_random_uuid(),
  hs6_code text not null references public.commodities(hs6_code) on update cascade,
  origin_m49 text not null references public.countries(m49_code),
  dest_m49 text not null references public.countries(m49_code),
  period text not null check (period ~ '^[0-9]{4}([0-9]{2})?$'),
  flow_mode text not null check (flow_mode in ('mirror_import','direct_export','global_import')),
  trade_value_usd numeric(20,2) not null default 0,
  net_weight_kg numeric(20,3) not null default 0,
  unit_value_usd_mt numeric(20,2) not null default 0,
  yoy_growth_pct numeric(8,3) not null default 0,
  applied_tariff_pct numeric(8,3),
  opportunity_score numeric(5,2) not null default 0 check (opportunity_score between 0 and 100),
  data_source text not null,
  fetched_at timestamptz not null default now(),
  unique(hs6_code,origin_m49,dest_m49,period,flow_mode)
);
create index if not exists market_demand_corridor_idx on public.market_demand(hs6_code,origin_m49,period,flow_mode);
create index if not exists market_demand_dest_score_idx on public.market_demand(dest_m49,opportunity_score desc);

create table if not exists public.buyers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  company_name text not null,
  normalized_domain text,
  country_iso2 char(2),
  city text,
  website text,
  discovery_source text not null default 'manual' check (discovery_source in ('importyeti_bol','serper_dork','wayback_cdx','file_upload','manual','csv_import')),
  importyeti_slug text,
  total_shipments integer not null default 0 check(total_shipments>=0),
  shipments_12m integer not null default 0 check(shipments_12m>=0),
  last_shipment_date date,
  matched_hs_codes jsonb not null default '[]'::jsonb,
  registry_jurisdiction text,
  registry_number text,
  registry_status text,
  incorporation_date date,
  opencorporates_url text,
  domain_mx_valid boolean,
  credibility_score numeric(5,2) not null default 0 check(credibility_score between 0 and 100),
  crm_stage text not null default 'New' check(crm_stage in ('New','Verified','Contacted','Sample Sent','Negotiating','Won','Archived')),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(id,user_id)
);
create unique index if not exists buyers_domain_per_user_uq on public.buyers(user_id,normalized_domain) where normalized_domain is not null;
create index if not exists buyers_user_stage_idx on public.buyers(user_id,crm_stage,updated_at desc);
create index if not exists buyers_company_search_idx on public.buyers using gin(to_tsvector('simple',company_name));

create table if not exists public.buyer_shipments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  buyer_id uuid not null,
  bol_number text,
  arrival_date date,
  shipper_name text,
  shipper_country text,
  hs_code text,
  product_description text,
  weight_kg numeric(18,3),
  teu_count numeric(10,3),
  port_of_entry text,
  created_at timestamptz not null default now(),
  foreign key(buyer_id,user_id) references public.buyers(id,user_id) on delete cascade,
  unique(user_id,bol_number)
);
create index if not exists buyer_shipments_buyer_date_idx on public.buyer_shipments(user_id,buyer_id,arrival_date desc);
create table if not exists public.buyer_contacts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  buyer_id uuid not null,
  full_name text,
  job_title text,
  email text,
  phone text,
  linkedin_url text,
  source_url text,
  verified_status text not null default 'unverified',
  created_at timestamptz not null default now(),
  foreign key(buyer_id,user_id) references public.buyers(id,user_id) on delete cascade
);
create index if not exists buyer_contacts_owner_idx on public.buyer_contacts(user_id,buyer_id);

create table if not exists public.compliance_alerts (
  id uuid primary key default gen_random_uuid(),
  hs6_code text not null,
  origin_iso2 char(2),
  dest_market text not null default 'GLOBAL' check(dest_market in ('EU','US','GLOBAL')),
  agency text not null check(agency in ('US_FDA','EU_RASFF')),
  external_ref_id text not null unique,
  event_date date,
  firm_name text,
  hazard_category text,
  charge_or_contaminant text,
  raw_payload jsonb not null default '{}'::jsonb,
  inserted_at timestamptz not null default now()
);
create index if not exists compliance_hs_origin_date_idx on public.compliance_alerts(hs6_code,origin_iso2,event_date desc);

create table if not exists public.preshipment_checklists (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  buyer_id uuid,
  hs6_code text not null references public.commodities(hs6_code),
  origin_iso2 char(2) not null,
  dest_iso2 char(2) not null,
  incoterm text not null default 'FOB' check(incoterm in ('FOB','CFR','CIF','DDP')),
  eudr_geojson jsonb,
  checklist_items jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  foreign key(buyer_id,user_id) references public.buyers(id,user_id) on delete cascade
);
create unique index if not exists checklist_corridor_user_uq on public.preshipment_checklists(user_id,coalesce(buyer_id,'00000000-0000-0000-0000-000000000000'::uuid),hs6_code,origin_iso2,dest_iso2);

create table if not exists public.api_response_cache (
  cache_key text primary key,
  provider text not null,
  payload jsonb not null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index if not exists api_response_cache_expiry_idx on public.api_response_cache(expires_at);

create table if not exists public.connector_settings (
  user_id uuid not null references auth.users(id) on delete cascade,
  provider text not null check(provider in ('comtrade','usda_fas','importyeti','serper','opencorporates','fda_ddapi')),
  vault_secret_id uuid references vault.secrets(id) on delete set null,
  daily_credit_limit numeric(12,2),
  is_enabled boolean not null default true,
  updated_at timestamptz not null default now(),
  primary key(user_id,provider)
);
create table if not exists public.api_usage_ledger (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade,
  provider text not null,
  endpoint text not null,
  credits_used numeric(12,3) not null default 0,
  credits_remaining numeric(12,3),
  status_code integer,
  called_at timestamptz not null default now()
);
create index if not exists api_ledger_user_provider_date_idx on public.api_usage_ledger(user_id,provider,called_at desc);

create or replace function public.set_updated_at() returns trigger language plpgsql set search_path=public as $$ begin new.updated_at=now(); return new; end $$;
create trigger buyers_updated_at before update on public.buyers for each row execute function public.set_updated_at();
create trigger checklists_updated_at before update on public.preshipment_checklists for each row execute function public.set_updated_at();
revoke all on function public.set_updated_at() from public,anon,authenticated;

-- All public tables are RLS protected; reference/feed data is read-only to client roles.
do $$ declare t text; begin
  foreach t in array array['commodities','countries','market_demand','buyers','buyer_shipments','buyer_contacts','compliance_alerts','preshipment_checklists','api_response_cache','connector_settings','api_usage_ledger'] loop
    execute format('alter table public.%I enable row level security',t);
  end loop;
end $$;
create policy "authenticated read commodities" on public.commodities for select to authenticated using (true);
create policy "service manages commodities" on public.commodities for all to service_role using (true) with check (true);
create policy "authenticated read countries" on public.countries for select to authenticated using (true);
create policy "service manages countries" on public.countries for all to service_role using (true) with check (true);
create policy "authenticated read market demand" on public.market_demand for select to authenticated using (true);
create policy "service manages market demand" on public.market_demand for all to service_role using (true) with check (true);
create policy "authenticated read compliance feed" on public.compliance_alerts for select to authenticated using (true);
create policy "service manages compliance feed" on public.compliance_alerts for all to service_role using (true) with check (true);

create policy "buyers owner select" on public.buyers for select to authenticated using ((select auth.uid())=user_id);
create policy "buyers owner insert" on public.buyers for insert to authenticated with check ((select auth.uid())=user_id);
create policy "buyers owner update" on public.buyers for update to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
create policy "buyers owner delete" on public.buyers for delete to authenticated using ((select auth.uid())=user_id);
create policy "shipments owner all" on public.buyer_shipments for all to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
create policy "contacts owner all" on public.buyer_contacts for all to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
create policy "checklists owner all" on public.preshipment_checklists for all to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
create policy "connector settings owner all" on public.connector_settings for all to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
create policy "api ledger owner select" on public.api_usage_ledger for select to authenticated using ((select auth.uid())=user_id);
create policy "api ledger owner insert" on public.api_usage_ledger for insert to authenticated with check ((select auth.uid())=user_id);
create policy "service manages api ledger" on public.api_usage_ledger for all to service_role using (true) with check (true);
create policy "cache service role only" on public.api_response_cache for all to service_role using (true) with check (true);

-- Restrict secrets to the server's service-role client. End users receive only the vault UUID reference.
create or replace function public.store_workspace_connector_secret(p_user_id uuid,p_provider text,p_secret text,p_daily_limit numeric default null)
returns uuid language plpgsql security definer set search_path=public,vault,extensions as $$
declare sid uuid;
begin
  if coalesce(auth.role(),'') <> 'service_role' then raise exception 'service role required'; end if;
  sid := vault.create_secret(p_secret, p_user_id::text||':'||p_provider, 'AgroExport workspace connector key');
  insert into public.connector_settings(user_id,provider,vault_secret_id,daily_credit_limit,is_enabled)
  values(p_user_id,p_provider,sid,p_daily_limit,true)
  on conflict(user_id,provider) do update set vault_secret_id=excluded.vault_secret_id,daily_credit_limit=coalesce(excluded.daily_credit_limit,connector_settings.daily_credit_limit),updated_at=now();
  return sid;
end $$;
create or replace function public.read_workspace_connector_secret(p_user_id uuid,p_provider text)
returns text language sql security definer set search_path=public,vault as $$
  select d.decrypted_secret from public.connector_settings s join vault.decrypted_secrets d on d.id=s.vault_secret_id
  where s.user_id=p_user_id and s.provider=p_provider and s.is_enabled=true and coalesce(auth.role(),'')='service_role' limit 1
$$;
revoke all on function public.store_workspace_connector_secret(uuid,text,text,numeric) from public,anon,authenticated;
revoke all on function public.read_workspace_connector_secret(uuid,text) from public,anon,authenticated;
grant execute on function public.store_workspace_connector_secret(uuid,text,text,numeric) to service_role;
grant execute on function public.read_workspace_connector_secret(uuid,text) to service_role;

grant select on public.commodities,public.countries,public.market_demand,public.compliance_alerts to authenticated;
grant all on public.commodities,public.countries,public.market_demand,public.compliance_alerts,public.api_response_cache to service_role;
grant select,insert,update,delete on public.buyers,public.buyer_shipments,public.buyer_contacts,public.preshipment_checklists to authenticated;
revoke insert,update,delete on public.connector_settings from authenticated;
grant select on public.connector_settings to authenticated;
grant insert(user_id,provider,daily_credit_limit,is_enabled),update(user_id,provider,daily_credit_limit,is_enabled) on public.connector_settings to authenticated;
grant select,insert on public.api_usage_ledger to authenticated;
revoke all on public.api_response_cache from anon,authenticated;
grant all on public.buyers,public.buyer_shipments,public.buyer_contacts,public.preshipment_checklists,public.connector_settings,public.api_usage_ledger to service_role;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('exhibitor-uploads','exhibitor-uploads',false,26214400,array['application/pdf','text/csv','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','application/json'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
create policy "exhibitor uploads owner read" on storage.objects for select to authenticated using(bucket_id='exhibitor-uploads' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy "exhibitor uploads owner insert" on storage.objects for insert to authenticated with check(bucket_id='exhibitor-uploads' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy "exhibitor uploads owner delete" on storage.objects for delete to authenticated using(bucket_id='exhibitor-uploads' and (storage.foldername(name))[1]=(select auth.uid())::text);
