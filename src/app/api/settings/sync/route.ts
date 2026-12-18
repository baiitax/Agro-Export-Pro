import {NextRequest,NextResponse} from 'next/server'
import {z} from 'zod'
import {requireUser} from '@/lib/supabase/auth'
const schema=z.object({job:z.enum(['sync-trade-flows','sync-fda-refusals','harvest-dork-leads']),commodity:z.string().max(120).optional()})
export async function POST(request:NextRequest){try{const{user,supabase}=await requireUser();const body=schema.parse(await request.json());const{data,error}=await supabase.functions.invoke(body.job,{body:{manual:true,user_id:user.id,commodity:body.commodity}});if(error)return NextResponse.json({error:error.message},{status:502});return NextResponse.json({accepted:true,data})}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Could not start sync'},{status:e instanceof z.ZodError?400:401})}}
