import {NextResponse} from 'next/server'
import {requireUser} from '@/lib/supabase/auth'
import {createAdminClient} from '@/lib/supabase/admin'
export const runtime='nodejs'
export async function GET(_req:Request,{params}:{params:Promise<{id:string}>}){try{const{user}=await requireUser();const{id}=await params;const{data,error}=await createAdminClient().from('accounts').select('id').eq('user_id',user.id).eq('source_buyer_id',id).maybeSingle();if(error||!data)return NextResponse.json({error:'Convert this lead to an account first.'},{status:404});return NextResponse.json(data)}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Could not find account'},{status:500})}}
