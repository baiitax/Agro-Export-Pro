import 'server-only'
import {createClient} from './server'
export async function requireUser(){const supabase=await createClient();const{data:{user},error}=await supabase.auth.getUser();if(error||!user)throw new Error('Authentication required');return{user,supabase}}
