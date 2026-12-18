import {NextRequest,NextResponse} from 'next/server'
import {timingSafeEqual} from 'node:crypto'
import {createAdminClient} from '@/lib/supabase/admin'
import {renewGmailWatch} from '@/lib/gmail/client'
export const runtime='nodejs'
export const maxDuration=60
function trusted(req:NextRequest){const a=Buffer.from(req.headers.get('x-cron-secret')||''),b=Buffer.from(process.env.CRON_WEBHOOK_SECRET||'');return b.length>0&&a.length===b.length&&timingSafeEqual(a,b)}
export async function POST(req:NextRequest){if(!trusted(req))return NextResponse.json({error:'Forbidden'},{status:403});if(!process.env.GMAIL_PUBSUB_TOPIC)return NextResponse.json({ok:true,skipped:'GMAIL_PUBSUB_TOPIC not configured'});const db=createAdminClient();const{data,error}=await db.from('gmail_connections').select('id').eq('oauth_mode','full_sync').eq('status','active');if(error)return NextResponse.json({error:error.message},{status:500});const results=[];for(const c of data||[])try{const result=await renewGmailWatch(c.id);results.push({id:c.id,expiresAt:result?.expiration||null})}catch(e){results.push({id:c.id,error:e instanceof Error?e.message:'watch_renewal_failed'})}return NextResponse.json({ok:true,renewed:results.filter(x=>!x.error).length,results})}
