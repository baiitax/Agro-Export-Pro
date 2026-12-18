import {NextRequest,NextResponse} from 'next/server'
import {z} from 'zod'
import {requireUser} from '@/lib/supabase/auth'
import {scanWayback} from '@/lib/connectors/discovery'
const schema=z.object({domain:z.string().min(3).max(255)})
export async function POST(request:NextRequest){try{await requireUser();const body=schema.parse(await request.json());return NextResponse.json(await scanWayback(body.domain))}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Wayback scan failed'},{status:e instanceof z.ZodError?400:401})}}
