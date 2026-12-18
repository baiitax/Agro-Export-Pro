import {createServerClient} from '@supabase/ssr'
import {NextResponse,type NextRequest} from 'next/server'
import type {Database} from '@/types/database.types'
export async function proxy(request:NextRequest){
  let response=NextResponse.next({request})
  const url=process.env.NEXT_PUBLIC_SUPABASE_URL;const key=process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY
  if(!url||!key)return response
  const supabase=createServerClient<Database>(url,key,{cookies:{getAll:()=>request.cookies.getAll(),setAll(cookies){cookies.forEach(({name,value})=>request.cookies.set(name,value));response=NextResponse.next({request});cookies.forEach(({name,value,options})=>response.cookies.set(name,value,options))}}})
  const {data:{user}}=await supabase.auth.getUser()
  const protectedRoute=['/markets','/discover','/crm','/compliance','/settings'].some(path=>request.nextUrl.pathname===path||request.nextUrl.pathname.startsWith(path+'/'))
  if(protectedRoute&&!user){const target=request.nextUrl.clone();target.pathname='/login';target.searchParams.set('next',request.nextUrl.pathname);return NextResponse.redirect(target)}
  if(request.nextUrl.pathname==='/login'&&user){const target=request.nextUrl.clone();target.pathname='/markets';target.search='';return NextResponse.redirect(target)}
  return response
}
export const config={matcher:['/markets/:path*','/discover/:path*','/crm/:path*','/compliance/:path*','/settings/:path*','/login']}
