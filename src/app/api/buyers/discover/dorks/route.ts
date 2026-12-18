import {NextRequest,NextResponse} from 'next/server'
import {z} from 'zod'
import {requireUser} from '@/lib/supabase/auth'
import {runDorkSearch} from '@/lib/connectors/discovery'
export const runtime='nodejs'
const schema=z.object({query:z.string().trim().min(1).max(180)})
export async function POST(request:NextRequest){try{const{user,supabase}=await requireUser();const body=schema.parse(await request.json());try{const{data,error}=await supabase.functions.invoke('harvest-dork-leads',{body:{commodity:body.query}});if(!error&&data)return NextResponse.json(data)}catch{/* Local Edge Functions may not be running; keyless/directional search URLs are still returned. */}const result=await runDorkSearch(body.query,user.id);return NextResponse.json({templates:result.templates,serper:{mode:result.mode,results:result.results,message:(result as {message?:string}).message}})}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Dork harvest failed'},{status:e instanceof z.ZodError?400:e instanceof Error&&e.message==='Authentication required'?401:500})}}
