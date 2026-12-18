import {NextRequest,NextResponse} from 'next/server'
import {z} from 'zod'
import {requireUser} from '@/lib/supabase/auth'
import {importYeti} from '@/lib/connectors/importyeti'
export const runtime='nodejs'
const bodySchema=z.object({query:z.string().trim().min(1).max(250),kind:z.enum(['company','supplier']).default('company')})
export async function POST(request:NextRequest){try{const{user}=await requireUser();const body=bodySchema.parse(await request.json());const result=await importYeti(`${body.kind}/search`,{name:body.query},user.id);return NextResponse.json(result)}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'ImportYeti search failed'},{status:e instanceof z.ZodError?400:e instanceof Error&&e.message==='Authentication required'?401:429})}}
