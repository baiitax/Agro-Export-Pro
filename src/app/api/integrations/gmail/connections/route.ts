import {NextResponse} from 'next/server'
import {requireUser} from '@/lib/supabase/auth'
export const runtime='nodejs'
export async function GET(){try{const{user,supabase}=await requireUser();const{data,error}=await supabase.from('gmail_connections').select('id,email_address,display_name,signature_html,oauth_mode,granted_scopes,token_expires_at,last_history_id,watch_expires_at,daily_send_cap,sends_last_24h,min_delay_seconds,max_delay_seconds,status,created_at,updated_at').eq('user_id',user.id).order('created_at',{ascending:false});if(error)throw error;return NextResponse.json({connections:data||[]})}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Could not load Gmail accounts'},{status:500})}}
