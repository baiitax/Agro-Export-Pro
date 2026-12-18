import 'server-only'
import {createServerClient} from '@supabase/ssr'
import {cookies} from 'next/headers'
import type {Database} from '@/types/database.types'
export async function createClient(){
  const cookieStore=await cookies()
  const url=process.env.NEXT_PUBLIC_SUPABASE_URL
  const key=process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY
  if(!url||!key)throw new Error('Supabase URL and anon key are required. Copy .env.local.example and configure local Supabase.')
  return createServerClient<Database>(url,key,{cookies:{getAll(){return cookieStore.getAll()},setAll(cookiesToSet){try{cookiesToSet.forEach(({name,value,options})=>cookieStore.set(name,value,options))}catch{/* Server Components cannot write cookies; proxy.ts refreshes sessions. */}}}})
}
