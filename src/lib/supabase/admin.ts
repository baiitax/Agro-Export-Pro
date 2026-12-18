import 'server-only'
import {createClient as createSupabaseClient} from '@supabase/supabase-js'
import type {Database} from '@/types/database.types'
let admin:ReturnType<typeof createSupabaseClient<Database>>|undefined
export function createAdminClient(){if(!admin){const url=process.env.SUPABASE_URL||process.env.NEXT_PUBLIC_SUPABASE_URL;const key=process.env.SUPABASE_SERVICE_ROLE_KEY;if(!url||!key)throw new Error('SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are required for this server-only operation');admin=createSupabaseClient<Database>(url,key,{auth:{autoRefreshToken:false,persistSession:false,detectSessionInUrl:false}})}return admin}
