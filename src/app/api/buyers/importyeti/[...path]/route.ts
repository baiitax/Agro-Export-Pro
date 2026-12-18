import {NextRequest,NextResponse} from 'next/server'
import {requireUser} from '@/lib/supabase/auth'
import {importYeti} from '@/lib/connectors/importyeti'
type Context={params:Promise<{path:string[]}>}
export const runtime='nodejs'
export async function GET(request:NextRequest,{params}:Context){try{const{user}=await requireUser();const{path}=await params;const joined=path.join('/');const allowed=/^(company|supplier)\/search$/.test(joined)||/^company\/[a-z0-9_-]+(\/bols)?$/i.test(joined)||joined==='powerquery/us-import/companies'||joined==='powerquery/mx-import/declarations';if(!allowed)return NextResponse.json({error:'ImportYeti route is not supported.'},{status:404});const paramsObj=Object.fromEntries(request.nextUrl.searchParams);return NextResponse.json(await importYeti(joined,paramsObj,user.id))}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'ImportYeti request failed'},{status:401})}}
