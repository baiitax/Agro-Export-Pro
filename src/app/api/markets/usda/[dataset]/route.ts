import {NextResponse} from 'next/server'
import {requireUser} from '@/lib/supabase/auth'
import {fetchUsda,usdaPaths} from '@/lib/connectors/usda-fas'
type Context={params:Promise<{dataset:string}>}
export const runtime='nodejs'
export async function GET(_request:Request,{params}:Context){try{const{user}=await requireUser();const{dataset}=await params;if(!(dataset in usdaPaths))return NextResponse.json({error:'USDA dataset not supported'},{status:404});return NextResponse.json(await fetchUsda(dataset as keyof typeof usdaPaths,user.id))}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'USDA request failed'},{status:401})}}
