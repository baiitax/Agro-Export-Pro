import {NextRequest,NextResponse} from 'next/server'
import Papa from 'papaparse'
import {requireUser} from '@/lib/supabase/auth'
export async function GET(request:NextRequest){try{const{user,supabase}=await requireUser();const format=request.nextUrl.searchParams.get('format')||'json';const{data,error}=await supabase.from('buyers').select('*').eq('user_id',user.id).order('company_name');if(error)throw error;if(format==='csv'){const csv=Papa.unparse(data||[]);return new NextResponse(csv,{headers:{'Content-Type':'text/csv; charset=utf-8','Content-Disposition':'attachment; filename="agroexport-buyers.csv"'}})}return NextResponse.json(data||[])}catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Export failed'},{status:401})}}
