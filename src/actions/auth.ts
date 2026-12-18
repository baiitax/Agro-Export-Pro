'use server'
import {redirect} from 'next/navigation'
import {z} from 'zod'
import {createClient} from '@/lib/supabase/server'
export type AuthState={error?:string;success?:string}
const credentials=z.object({email:z.email(),password:z.string().min(8).max(128)})
export async function signInAction(_prev:AuthState,formData:FormData):Promise<AuthState>{
 const mode=String(formData.get('mode')||'password');const raw={email:String(formData.get('email')||''),password:String(formData.get('password')||'')};const supabase=await createClient()
 if(mode==='magic'){
  const parsed=z.email().safeParse(raw.email);if(!parsed.success)return{error:'Enter a valid email address.'}
  const{error}=await supabase.auth.signInWithOtp({email:raw.email,options:{emailRedirectTo:`${process.env.NEXT_PUBLIC_APP_URL||'http://localhost:3000'}/auth/callback?next=/markets`}})
  return error?{error:error.message}:{success:'Magic link sent. Check your inbox to continue.'}
 }
 if(mode==='signup'){
  const parsed=credentials.safeParse(raw);if(!parsed.success)return{error:'Use a valid email and a password of at least 8 characters.'}
  const{data,error}=await supabase.auth.signUp({email:raw.email,password:raw.password,options:{emailRedirectTo:`${process.env.NEXT_PUBLIC_APP_URL||'http://localhost:3000'}/auth/callback?next=/markets`}})
  if(error)return{error:error.message};if(!data.session)return{success:'Account created. Check your email to confirm, then sign in.'}
  redirect('/markets')
 }
 const parsed=credentials.safeParse(raw);if(!parsed.success)return{error:'Use a valid email and a password of at least 8 characters.'}
 const{error}=await supabase.auth.signInWithPassword({email:raw.email,password:raw.password});if(error)return{error:error.message}
 redirect('/markets')
}
