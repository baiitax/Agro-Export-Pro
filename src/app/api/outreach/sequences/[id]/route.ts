import {NextRequest,NextResponse} from 'next/server'
import {z} from 'zod'
import {requireUser} from '@/lib/supabase/auth'
import {createAdminClient} from '@/lib/supabase/admin'
export const runtime='nodejs'
const schema=z.object({status:z.enum(['active','paused','draft'])})
export async function PATCH(req:NextRequest,{params}:{params:Promise<{id:string}>}){try{const{user}=await requireUser();const{id}=await params;const p=schema.safeParse(await req.json());if(!p.success)return NextResponse.json({error:'Invalid sequence status'},{status:400});const{error}=await createAdminClient().from('outreach_sequences').update({status:p.data.status}).eq('id',id).eq('user_id',user.id);if(error)throw error;return NextResponse.json({ok:true})}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Could not update sequence'},{status:500})}}
