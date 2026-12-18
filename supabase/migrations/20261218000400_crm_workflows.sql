-- Atomic lead conversion and lease-based queue claiming for concurrent Edge Function invocations.
create or replace function public.promote_buyer_to_account(p_user_id uuid,p_buyer_id uuid,p_hs6_code text,p_origin_iso2 text,p_contact jsonb default null,p_quantity_mt numeric default null,p_target_price_usd_mt numeric default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare b public.buyers%rowtype; a public.accounts%rowtype; c_id uuid; d public.deals%rowtype; deal_title text; was_existing boolean := false;
begin
 if coalesce(auth.role(),'') <> 'service_role' then raise exception 'service role required'; end if;
 select * into b from public.buyers where id=p_buyer_id and user_id=p_user_id for update;
 if not found then raise exception 'Lead not found in this workspace'; end if;
 if not exists(select 1 from public.commodities where hs6_code=p_hs6_code) then raise exception 'Unknown HS6 code'; end if;
 select * into a from public.accounts where user_id=p_user_id and source_buyer_id=b.id for update;
 if not found then
   insert into public.accounts as existing_account(user_id,source_buyer_id,company_name,domain,country_iso2,account_type)
   values(p_user_id,b.id,b.company_name,b.normalized_domain,b.country_iso2,'Prospect')
   on conflict(user_id,(lower(domain))) where domain is not null do update set company_name=excluded.company_name,source_buyer_id=coalesce(existing_account.source_buyer_id,excluded.source_buyer_id)
   returning * into a;
 end if;
 if p_contact is not null and coalesce(p_contact->>'email','')<>'' then
   insert into public.contacts(user_id,account_id,full_name,first_name,role_title,email,phone_whatsapp,is_primary,email_status)
   values(p_user_id,a.id,nullif(p_contact->>'full_name',''),nullif(p_contact->>'first_name',''),nullif(p_contact->>'role_title',''),nullif(lower(p_contact->>'email'),''),nullif(p_contact->>'phone_whatsapp',''),true,'unverified')
   on conflict do nothing returning id into c_id;
   if c_id is null then select id into c_id from public.contacts where user_id=p_user_id and account_id=a.id and lower(email)=lower(p_contact->>'email') limit 1; end if;
 end if;
 deal_title:=b.company_name||' · '||p_hs6_code||' export partnership';
 select * into d from public.deals where user_id=p_user_id and account_id=a.id and hs6_code=p_hs6_code and stage not in ('Lost / Seasonal Nurture') order by created_at desc limit 1;
 was_existing:=found;
 if not found then
   insert into public.deals(user_id,account_id,primary_contact_id,title,hs6_code,origin_iso2,stage,probability_pct,quantity_mt,target_price_usd_mt)
   values(p_user_id,a.id,c_id,deal_title, p_hs6_code,upper(p_origin_iso2),'Qualified Lead',10,p_quantity_mt,p_target_price_usd_mt) returning * into d;
 end if;
 return jsonb_build_object('account_id',a.id,'contact_id',c_id,'deal_id',d.id,'already_converted',was_existing);
end $$;
revoke all on function public.promote_buyer_to_account(uuid,uuid,text,text,jsonb,numeric,numeric) from public,anon,authenticated;
grant execute on function public.promote_buyer_to_account(uuid,uuid,text,text,jsonb,numeric,numeric) to service_role;

create or replace function public.claim_due_outreach_enrollments(p_claim uuid,p_limit int default 20)
returns table(enrollment_id uuid) language plpgsql security definer set search_path=public as $$
begin
 if coalesce(auth.role(),'') <> 'service_role' then raise exception 'service role required'; end if;
 return query
 with due as (
   select e.id from public.sequence_enrollments e
   join public.outreach_sequences s on s.id=e.sequence_id and s.user_id=e.user_id and s.status='active'
   where e.status='active' and e.next_send_at<=now() and (e.claimed_until is null or e.claimed_until<now())
   order by e.next_send_at limit least(greatest(p_limit,1),100) for update of e skip locked
 )
 update public.sequence_enrollments e set claim_token=p_claim,claimed_until=now()+interval '4 minutes'
 from due where e.id=due.id returning e.id;
end $$;
revoke all on function public.claim_due_outreach_enrollments(uuid,int) from public,anon,authenticated;
grant execute on function public.claim_due_outreach_enrollments(uuid,int) to service_role;
