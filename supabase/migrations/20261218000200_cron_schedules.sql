-- Local defaults. In hosted Supabase, replace both Vault secrets before enabling the schedules.
do $$ begin
  if not exists(select 1 from vault.secrets where name='agroexport-edge-base-url') then
    perform vault.create_secret('http://kong:8000/functions/v1','agroexport-edge-base-url','Supabase Edge Function base URL; replace with hosted project URL in production');
  end if;
  if not exists(select 1 from vault.secrets where name='agroexport-cron-webhook-secret') then
    perform vault.create_secret('local-cron-secret-change-me','agroexport-cron-webhook-secret','Shared secret for pg_cron to Edge Function requests; rotate for production');
  end if;
end $$;

do $$ begin
  if exists(select 1 from cron.job where jobname='agroexport-sync-trade-flows') then perform cron.unschedule('agroexport-sync-trade-flows'); end if;
  if exists(select 1 from cron.job where jobname='agroexport-sync-fda-refusals') then perform cron.unschedule('agroexport-sync-fda-refusals'); end if;
  if exists(select 1 from cron.job where jobname='agroexport-harvest-dork-leads') then perform cron.unschedule('agroexport-harvest-dork-leads'); end if;
  if exists(select 1 from cron.job where jobname='agroexport-process-outreach-queue') then perform cron.unschedule('agroexport-process-outreach-queue'); end if;
  if exists(select 1 from cron.job where jobname='agroexport-sync-gmail-replies') then perform cron.unschedule('agroexport-sync-gmail-replies'); end if;
  if exists(select 1 from cron.job where jobname='agroexport-renew-gmail-watches') then perform cron.unschedule('agroexport-renew-gmail-watches'); end if;
  if exists(select 1 from cron.job where jobname='agroexport-cache-cleanup') then perform cron.unschedule('agroexport-cache-cleanup'); end if;
end $$;

select cron.schedule('agroexport-sync-trade-flows','0 3 * * 1',$job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='agroexport-edge-base-url' limit 1)||'/sync-trade-flows',
    headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='agroexport-cron-webhook-secret' limit 1)),
    body := jsonb_build_object('scheduled',true)
  );
$job$);
select cron.schedule('agroexport-sync-fda-refusals','0 4 * * *',$job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='agroexport-edge-base-url' limit 1)||'/sync-fda-refusals',
    headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='agroexport-cron-webhook-secret' limit 1)),
    body := jsonb_build_object('scheduled',true)
  );
$job$);
select cron.schedule('agroexport-harvest-dork-leads','0 5 * * *',$job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='agroexport-edge-base-url' limit 1)||'/harvest-dork-leads',
    headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='agroexport-cron-webhook-secret' limit 1)),
    body := jsonb_build_object('scheduled',true,'commodity','cocoa beans')
  );
$job$);
select cron.schedule('agroexport-process-outreach-queue','*/5 * * * *',$job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='agroexport-edge-base-url' limit 1)||'/process-outreach-queue',
    headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='agroexport-cron-webhook-secret' limit 1)),
    body := jsonb_build_object('scheduled',true)
  );
$job$);
select cron.schedule('agroexport-sync-gmail-replies','*/10 * * * *',$job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='agroexport-edge-base-url' limit 1)||'/sync-gmail-replies',
    headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='agroexport-cron-webhook-secret' limit 1)),
    body := jsonb_build_object('scheduled',true)
  );
$job$);
select cron.schedule('agroexport-renew-gmail-watches','0 2 */5 * *',$job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='agroexport-edge-base-url' limit 1)||'/renew-gmail-watches',
    headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='agroexport-cron-webhook-secret' limit 1)),
    body := jsonb_build_object('scheduled',true)
  );
$job$);
select cron.schedule('agroexport-cache-cleanup','0 2 * * *',$job$
  do $$ begin
    delete from public.api_response_cache where expires_at < now();
    delete from cron.job_run_details where end_time < now() - interval '14 days';
  end $$;
$job$);
