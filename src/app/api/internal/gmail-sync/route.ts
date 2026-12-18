import {NextRequest,NextResponse} from 'next/server'
import {timingSafeEqual} from 'node:crypto'
import {createAdminClient} from '@/lib/supabase/admin'
import {syncGmailHistory} from '@/lib/gmail/sync-history'
export const runtime='nodejs'
export const maxDuration=60
function trusted(req:NextRequest){const a=Buffer.from(req.headers.get('x-cron-secret')||''),b=Buffer.from(process.env.CRON_WEBHOOK_SECRET||'');return b.length>0&&a.length===b.length&&timingSafeEqual(a,b)}
export async function POST(req:NextRequest){if(!trusted(req))return NextResponse.json({error:'Forbidden'},{status:403});const db=createAdminClient();const body=await req.json().catch(()=>({}));let query=db.from('gmail_connections').select('id').eq('oauth_mode','full_sync').eq('status','active');if(body.connectionId)query=query.eq('id',body.connectionId);const{data,error}=await query;if(error)return NextResponse.json({error:error.message},{status:500});const results=[];for(const c of data||[])try{results.push({id:c.id,...await syncGmailHistory(c.id)})}catch(e){results.push({id:c.id,error:e instanceof Error?e.message:'sync_failed'})}return NextResponse.json({ok:true,processed:results.length,results})}
