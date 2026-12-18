-- Export partnership CRM, dedicated Gmail OAuth mailboxes, outreach and two-way inbox.
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.gmail_connections (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  email_address text not null,
  display_name text,
  signature_html text not null default '',
  oauth_mode text not null check (oauth_mode in ('send_only','full_sync')),
  granted_scopes text[] not null default '{}',
  encrypted_access_token text not null,
  encrypted_refresh_token text not null,
  token_expires_at timestamptz,
  last_history_id text,
  watch_expires_at timestamptz,
  daily_send_cap int not null default 50 check (daily_send_cap between 1 and 150),
  sends_last_24h int not null default 0 check (sends_last_24h >= 0),
  min_delay_seconds int not null default 60 check (min_delay_seconds >= 0),
  max_delay_seconds int not null default 180 check (max_delay_seconds >= min_delay_seconds),
  status text not null default 'active' check (status in ('active','token_expired','paused')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(id,user_id),
  unique(user_id,email_address)
);
create index if not exists gmail_connections_user_status_idx on public.gmail_connections(user_id,status);
create table if not exists public.gmail_send_events (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  gmail_connection_id uuid not null references public.gmail_connections(id) on delete cascade,
  status text not null default 'reserved' check(status in ('reserved','sent','failed')),
  reserved_at timestamptz not null default now(), sent_at timestamptz, gmail_message_id text unique, error_text text
);
create index if not exists gmail_send_events_cap_idx on public.gmail_send_events(gmail_connection_id,reserved_at desc) where status in ('reserved','sent');
create or replace function public.reserve_gmail_send(p_user_id uuid,p_connection_id uuid,p_daily_cap int,p_min_delay_seconds int default 0)
returns uuid language plpgsql security definer set search_path=public as $$
declare event_id uuid; used int; last_sent timestamptz;
begin
 if coalesce(auth.role(),'') <> 'service_role' then raise exception 'service role required'; end if;
 perform 1 from public.gmail_connections where id=p_connection_id and user_id=p_user_id and status='active' for update;
 if not found then return null; end if;
 select max(reserved_at) into last_sent from public.gmail_send_events where gmail_connection_id=p_connection_id and status in ('reserved','sent');
 if last_sent is not null and last_sent>now()-make_interval(secs=>greatest(p_min_delay_seconds,0)) then return null; end if;
 delete from public.gmail_send_events where gmail_connection_id=p_connection_id and ((status='reserved' and reserved_at<now()-interval '15 minutes') or (status<>'reserved' and reserved_at<now()-interval '48 hours'));
 select count(*) into used from public.gmail_send_events where gmail_connection_id=p_connection_id and status in ('reserved','sent') and reserved_at>now()-interval '24 hours';
 if used>=least(greatest(p_daily_cap,1),150) then return null; end if;
 insert into public.gmail_send_events(user_id,gmail_connection_id,status) values(p_user_id,p_connection_id,'reserved') returning id into event_id;
 update public.gmail_connections set sends_last_24h=used+1 where id=p_connection_id;
 return event_id;
end $$;
create or replace function public.finish_gmail_send(p_event_id uuid,p_status text,p_message_id text default null,p_error text default null)
returns void language plpgsql security definer set search_path=public as $$
declare connection_id uuid; used int;
begin
 if coalesce(auth.role(),'') <> 'service_role' then raise exception 'service role required'; end if;
 update public.gmail_send_events set status=p_status,sent_at=case when p_status='sent' then now() else null end,gmail_message_id=p_message_id,error_text=left(p_error,1000) where id=p_event_id and p_status in ('sent','failed') returning gmail_connection_id into connection_id;
 if connection_id is not null then
   select count(*) into used from public.gmail_send_events where gmail_connection_id=connection_id and status in ('reserved','sent') and reserved_at>now()-interval '24 hours';
   update public.gmail_connections set sends_last_24h=used where id=connection_id;
 end if;
end $$;
revoke all on function public.reserve_gmail_send(uuid,uuid,int,int) from public,anon,authenticated;
revoke all on function public.finish_gmail_send(uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.reserve_gmail_send(uuid,uuid,int,int) to service_role;
grant execute on function public.finish_gmail_send(uuid,text,text,text) to service_role;

create table if not exists public.accounts (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  source_buyer_id uuid, company_name text not null, domain text, account_type text not null default 'Prospect'
    check(account_type in ('Prospect','Active Partner','Repeat Customer','Distributor','Churned')),
  country_iso2 char(2), timezone text, preferred_incoterm text check(preferred_incoterm is null or preferred_incoterm in ('FOB','CFR','CIF','DDP')),
  preferred_payment_terms text check(preferred_payment_terms is null or preferred_payment_terms in ('LC_AT_SIGHT','CAD','TT_ADVANCE_BALANCE','SBLC')),
  annual_volume_potential_mt numeric(14,3), lifetime_revenue_usd numeric(18,2) not null default 0,
  reorder_cycle_days int, next_reorder_date date, do_not_contact boolean not null default false,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(id,user_id), unique(id,user_id,source_buyer_id),
  foreign key(source_buyer_id,user_id) references public.buyers(id,user_id) on delete set null (source_buyer_id)
);
create unique index if not exists accounts_domain_per_user_uq on public.accounts(user_id,lower(domain)) where domain is not null;
create index if not exists accounts_user_type_idx on public.accounts(user_id,account_type,updated_at desc);

create table if not exists public.contacts (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  account_id uuid not null, full_name text, first_name text, role_title text, email text, phone_whatsapp text, linkedin_url text,
  is_primary boolean not null default false, email_status text not null default 'unverified'
    check(email_status in ('valid','unverified','bounced','unsubscribed')),
  unsubscribed_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(id,user_id), unique(id,user_id,account_id),
  foreign key(account_id,user_id) references public.accounts(id,user_id) on delete cascade
);
create index if not exists contacts_email_idx on public.contacts(lower(email)) where email is not null;
create unique index if not exists contacts_email_per_account_uq on public.contacts(user_id,account_id,lower(email)) where email is not null;
create index if not exists contacts_account_idx on public.contacts(user_id,account_id,is_primary desc);

create table if not exists public.deals (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  account_id uuid not null, primary_contact_id uuid, title text not null, hs6_code text not null references public.commodities(hs6_code),
  origin_iso2 char(2), dest_port text,
  stage text not null default 'Qualified Lead' check(stage in ('Qualified Lead','Outreach Active','Engaged / Replied','Sample & COA Review','Proforma & Negotiation','Contract & Trade Finance','Pre-Shipment & Inspection','Won / Active Customer','Lost / Seasonal Nurture')),
  quantity_mt numeric(14,3), target_price_usd_mt numeric(14,2), expected_value_usd numeric(20,2) generated always as (coalesce(quantity_mt,0)*coalesce(target_price_usd_mt,0)) stored,
  incoterm text check(incoterm is null or incoterm in ('FOB','CFR','CIF','DDP')),
  payment_terms text check(payment_terms is null or payment_terms in ('LC_AT_SIGHT','CAD','TT_ADVANCE_BALANCE','SBLC')),
  probability_pct int not null default 10 check(probability_pct between 0 and 100), expected_ship_date date, lost_reason text,
  next_action_date timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(id,user_id), unique(id,user_id,account_id),
  foreign key(account_id,user_id) references public.accounts(id,user_id) on delete cascade,
  foreign key(primary_contact_id,user_id,account_id) references public.contacts(id,user_id,account_id) on delete set null (primary_contact_id)
);
create index if not exists deals_pipeline_idx on public.deals(user_id,stage,next_action_date);
create index if not exists deals_account_idx on public.deals(user_id,account_id,updated_at desc);

create table if not exists public.sample_shipments (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  deal_id uuid not null, courier text not null check(courier in ('DHL','FedEx','UPS','Other')), tracking_number text,
  sample_weight_grams int check(sample_weight_grams is null or sample_weight_grams > 0), lot_reference text, coa_storage_path text,
  dispatched_at timestamptz, delivered_at timestamptz,
  lab_feedback_status text not null default 'Pending' check(lab_feedback_status in ('Pending','Approved','Spec Adjustment Needed','Rejected')),
  buyer_notes text, created_at timestamptz not null default now(),
  foreign key(deal_id,user_id) references public.deals(id,user_id) on delete cascade
);
create index if not exists samples_deal_idx on public.sample_shipments(user_id,deal_id,created_at desc);

create table if not exists public.commercial_quotes (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  deal_id uuid not null, quote_number text not null, quote_type text not null check(quote_type in ('LOI_OFFER','FCO','PROFORMA_INVOICE')),
  hs6_code text not null references public.commodities(hs6_code), crop_year text,
  specs_snapshot jsonb not null default '{}', quantity_mt numeric(14,3) not null, unit_price_usd_mt numeric(14,2) not null,
  total_usd numeric(20,2) generated always as (quantity_mt*unit_price_usd_mt) stored,
  incoterm text not null check(incoterm in ('FOB','CFR','CIF','DDP')), loading_port text, destination_port text,
  payment_terms text, validity_date date, pdf_storage_path text,
  status text not null default 'Draft' check(status in ('Draft','Sent','Accepted','Expired')),
  created_at timestamptz not null default now(), unique(user_id,quote_number),
  foreign key(deal_id,user_id) references public.deals(id,user_id) on delete cascade
);
create index if not exists commercial_quotes_deal_idx on public.commercial_quotes(user_id,deal_id,created_at desc);

create table if not exists public.outreach_templates (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  name text not null, category text not null check(category in ('Partnership Intro','Spec & COA Match','Sample Offer','Follow-Up Bump','Harvest Availability','Reorder Check-In')),
  subject_template text not null, body_html_template text not null, body_text_template text not null,
  default_attachment_paths jsonb not null default '[]', created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(id,user_id), unique(user_id,name)
);
create table if not exists public.outreach_sequences (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  gmail_connection_id uuid not null, name text not null, send_window_start_hour int not null default 8 check(send_window_start_hour between 0 and 23),
  send_window_end_hour int not null default 17 check(send_window_end_hour between 1 and 24),
  respect_recipient_timezone boolean not null default true, stop_on_reply boolean not null default true,
  status text not null default 'draft' check(status in ('draft','active','paused')),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique(id,user_id),
  foreign key(gmail_connection_id,user_id) references public.gmail_connections(id,user_id) on delete cascade,
  check(send_window_end_hour > send_window_start_hour)
);
create table if not exists public.sequence_steps (
  id uuid primary key default gen_random_uuid(), sequence_id uuid not null references public.outreach_sequences(id) on delete cascade,
  step_order int not null check(step_order between 1 and 50), delay_days int not null default 0 check(delay_days >= 0),
  send_as_same_thread boolean not null default true, subject_template text not null, body_html_template text not null,
  body_text_template text not null, require_manual_approval boolean not null default false, include_opt_out boolean not null default true, unique(sequence_id,step_order)
);
create table if not exists public.sequence_enrollments (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  sequence_id uuid not null, contact_id uuid not null, account_id uuid not null, deal_id uuid,
  current_step int not null default 1 check(current_step > 0),
  status text not null default 'active' check(status in ('active','awaiting_approval','replied_stopped','bounced_stopped','unsubscribed_stopped','completed','paused')),
  gmail_thread_id text, last_rfc_message_id text, original_subject text,
  subject_override text, body_text_override text, body_html_override text,
  next_send_at timestamptz, enrolled_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  foreign key(sequence_id,user_id) references public.outreach_sequences(id,user_id) on delete cascade,
  foreign key(contact_id,user_id,account_id) references public.contacts(id,user_id,account_id) on delete cascade,
  foreign key(account_id,user_id) references public.accounts(id,user_id) on delete cascade,
  foreign key(deal_id,user_id,account_id) references public.deals(id,user_id,account_id) on delete set null (deal_id)
);
alter table public.sequence_enrollments add column if not exists claim_token uuid;
alter table public.sequence_enrollments add column if not exists claimed_until timestamptz;
create index if not exists enrollment_due_idx on public.sequence_enrollments(next_send_at) where status='active';
create unique index if not exists account_source_buyer_uq on public.accounts(user_id,source_buyer_id) where source_buyer_id is not null;
create index if not exists enrollment_user_status_idx on public.sequence_enrollments(user_id,status,updated_at desc);
create unique index if not exists enrollment_once_per_contact_uq on public.sequence_enrollments(sequence_id,contact_id);

create table if not exists public.email_threads (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  gmail_connection_id uuid not null, gmail_thread_id text not null, account_id uuid, contact_id uuid, deal_id uuid,
  subject text, snippet text, last_message_at timestamptz, has_unread_reply boolean not null default false,
  reply_intent text check(reply_intent is null or reply_intent in ('Interested','Sample Request','Price/Terms Question','Compliance/COA Request','Not Now','Bounce','Unsubscribe')),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique(id,user_id),
  unique(gmail_connection_id,gmail_thread_id),
  foreign key(gmail_connection_id,user_id) references public.gmail_connections(id,user_id) on delete cascade,
  foreign key(account_id,user_id) references public.accounts(id,user_id) on delete set null (account_id),
  foreign key(contact_id,user_id,account_id) references public.contacts(id,user_id,account_id) on delete set null (contact_id),
  foreign key(deal_id,user_id,account_id) references public.deals(id,user_id,account_id) on delete set null (deal_id)
);
create index if not exists email_threads_inbox_idx on public.email_threads(user_id,has_unread_reply,last_message_at desc);
create table if not exists public.email_messages (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  thread_id uuid not null, gmail_message_id text not null unique, rfc_message_id text, in_reply_to text, references_header text,
  direction text not null check(direction in ('outbound','inbound')), from_email text not null, to_emails text[] not null default '{}', cc_emails text[] not null default '{}',
  subject text, body_text text, body_html text, attachments_meta jsonb not null default '[]', sent_at timestamptz not null,
  created_at timestamptz not null default now(),
  foreign key(thread_id,user_id) references public.email_threads(id,user_id) on delete cascade
);
create index if not exists email_messages_thread_sent_idx on public.email_messages(user_id,thread_id,sent_at);
create table if not exists public.crm_activities (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  account_id uuid, deal_id uuid, contact_id uuid,
  activity_type text not null check(activity_type in ('email_sent','email_replied','stage_change','call_note','whatsapp_note','sample_sent','pi_generated','task')),
  title text not null, description text, due_at timestamptz, completed_at timestamptz, created_at timestamptz not null default now(),
  foreign key(account_id,user_id) references public.accounts(id,user_id) on delete cascade,
  foreign key(deal_id,user_id,account_id) references public.deals(id,user_id,account_id) on delete cascade,
  foreign key(contact_id,user_id,account_id) references public.contacts(id,user_id,account_id) on delete cascade
);
create index if not exists crm_activities_timeline_idx on public.crm_activities(user_id,account_id,created_at desc);

-- Updated-at maintenance.
create trigger gmail_connections_updated_at before update on public.gmail_connections for each row execute function public.set_updated_at();
create trigger accounts_updated_at before update on public.accounts for each row execute function public.set_updated_at();
create trigger contacts_updated_at before update on public.contacts for each row execute function public.set_updated_at();
create trigger deals_updated_at before update on public.deals for each row execute function public.set_updated_at();
create trigger outreach_templates_updated_at before update on public.outreach_templates for each row execute function public.set_updated_at();
create trigger outreach_sequences_updated_at before update on public.outreach_sequences for each row execute function public.set_updated_at();
create trigger sequence_enrollments_updated_at before update on public.sequence_enrollments for each row execute function public.set_updated_at();
create trigger email_threads_updated_at before update on public.email_threads for each row execute function public.set_updated_at();

-- Tenant-scoped RLS. OAuth ciphertext is not granted to authenticated browser roles.
do $$ declare t text; begin foreach t in array array['gmail_connections','gmail_send_events','accounts','contacts','deals','sample_shipments','commercial_quotes','outreach_templates','outreach_sequences','sequence_enrollments','email_threads','email_messages','crm_activities'] loop execute format('alter table public.%I enable row level security',t); execute format('create policy %I on public.%I for all to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id)',t||'_owner_all',t); end loop; end $$;
alter table public.sequence_steps enable row level security;
create policy sequence_steps_owner_all on public.sequence_steps for all to authenticated using (exists(select 1 from public.outreach_sequences s where s.id=sequence_id and s.user_id=(select auth.uid()))) with check (exists(select 1 from public.outreach_sequences s where s.id=sequence_id and s.user_id=(select auth.uid())));

-- No browser role can select or mutate token ciphertext; server-side service role performs OAuth operations.
revoke all on public.gmail_connections from anon,authenticated;
revoke all on public.gmail_send_events from anon,authenticated;
grant select(id,user_id,email_address,display_name,signature_html,oauth_mode,granted_scopes,token_expires_at,last_history_id,watch_expires_at,daily_send_cap,sends_last_24h,min_delay_seconds,max_delay_seconds,status,created_at,updated_at) on public.gmail_connections to authenticated;
grant update(signature_html,daily_send_cap,min_delay_seconds,max_delay_seconds,status) on public.gmail_connections to authenticated;
grant select,insert,update,delete on public.accounts,public.contacts,public.deals,public.sample_shipments,public.commercial_quotes,public.outreach_templates,public.outreach_sequences,public.sequence_steps,public.sequence_enrollments,public.email_threads,public.email_messages,public.crm_activities to authenticated;
grant all on public.gmail_connections,public.gmail_send_events,public.accounts,public.contacts,public.deals,public.sample_shipments,public.commercial_quotes,public.outreach_templates,public.outreach_sequences,public.sequence_steps,public.sequence_enrollments,public.email_threads,public.email_messages,public.crm_activities to service_role;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('crm-documents','crm-documents',false,26214400,array['application/pdf','image/png','image/jpeg'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
create policy crm_documents_owner_read on storage.objects for select to authenticated using(bucket_id='crm-documents' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy crm_documents_owner_insert on storage.objects for insert to authenticated with check(bucket_id='crm-documents' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy crm_documents_owner_update on storage.objects for update to authenticated using(bucket_id='crm-documents' and (storage.foldername(name))[1]=(select auth.uid())::text) with check(bucket_id='crm-documents' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy crm_documents_owner_delete on storage.objects for delete to authenticated using(bucket_id='crm-documents' and (storage.foldername(name))[1]=(select auth.uid())::text);

-- Add the 4-step starter sequence to each new workspace as user-owned templates.
create or replace function public.seed_export_outreach_templates() returns trigger language plpgsql security definer set search_path=public as $$
begin
 insert into public.outreach_templates(user_id,name,category,subject_template,body_html_template,body_text_template) values
 (new.id,'Direct Supply Partnership Intro','Partnership Intro','{{commodity_name}} supply from {{origin_country}} | HS {{hs6_code}}','<p>Hello {{contact_first_name}},</p><p>I am reaching out about your focus on {{commodity_name}} (HS {{hs6_code}}). We work with export-ready origin supply and can share current crop-year specifications, COA, phytosanitary documents and EUDR geolocation information where applicable.</p><p>Who oversees onboarding new origin suppliers at {{company_name}}?</p><p>{{opt_out_line}}</p>','Hello {{contact_first_name}},\n\nI am reaching out about your focus on {{commodity_name}} (HS {{hs6_code}}). We work with export-ready origin supply and can share current crop-year specifications, COA, phytosanitary documents and EUDR geolocation information where applicable.\n\nWho oversees onboarding new origin suppliers at {{company_name}}?\n\n{{opt_out_line}}'),
 (new.id,'Technical Spec & Sample Offer','Spec & COA Match','Re: {{original_subject}}','<p>Hello {{contact_first_name}},</p><p>Following up with a technical spec sheet and recent independent lab results covering moisture, purity and relevant aflatoxin/MRL parameters. We can arrange a 500 g–1 kg representative courier sample for your review.</p><p>Would that be useful for your team?</p><p>{{opt_out_line}}</p>','Hello {{contact_first_name}},\n\nFollowing up with a technical spec sheet and recent independent lab results covering moisture, purity and relevant aflatoxin/MRL parameters. We can arrange a 500 g–1 kg representative courier sample for your review.\n\nWould that be useful for your team?\n\n{{opt_out_line}}'),
 (new.id,'Harvest Window & Indicative Pricing','Harvest Availability','Re: {{original_subject}}','<p>Hello {{contact_first_name}},</p><p>Our next harvest/loading window is {{harvest_window}} from {{loading_port}}. Indicative terms can be prepared on {{preferred_incoterm}} basis after confirming grade and destination.</p><p>Do you review spot trial containers or seasonal contracts?</p><p>{{opt_out_line}}</p>','Hello {{contact_first_name}},\n\nOur next harvest/loading window is {{harvest_window}} from {{loading_port}}. Indicative terms can be prepared on {{preferred_incoterm}} basis after confirming grade and destination.\n\nDo you review spot trial containers or seasonal contracts?\n\n{{opt_out_line}}'),
 (new.id,'Polite Close / Next-Season Check-In','Follow-Up Bump','Re: {{original_subject}}','<p>Hello {{contact_first_name}},</p><p>I will leave this with you for now. If origin supply becomes relevant ahead of your next purchasing window, I would be glad to reconnect with current specifications and availability.</p><p>{{opt_out_line}}</p>','Hello {{contact_first_name}},\n\nI will leave this with you for now. If origin supply becomes relevant ahead of your next purchasing window, I would be glad to reconnect with current specifications and availability.\n\n{{opt_out_line}}')
 on conflict(user_id,name) do nothing;
 return new;
end $$;
drop trigger if exists auth_user_seed_export_outreach on auth.users;
create trigger auth_user_seed_export_outreach after insert on auth.users for each row execute function public.seed_export_outreach_templates();
revoke all on function public.seed_export_outreach_templates() from public,anon,authenticated;
