import 'server-only'
import {createAdminClient} from '@/lib/supabase/admin'
import type {Json} from '@/types/database.types'
export async function cacheGet<T>(key:string):Promise<T|null>{try{const db=createAdminClient();const{data,error}=await db.from('api_response_cache').select('payload,expires_at').eq('cache_key',key).gt('expires_at',new Date().toISOString()).maybeSingle();if(error||!data)return null;return data.payload as T}catch{return null}}
export async function cacheSet(key:string,provider:string,payload:unknown,ttlSeconds:number){try{const db=createAdminClient();await db.from('api_response_cache').upsert({cache_key:key,provider,payload:payload as Json,expires_at:new Date(Date.now()+ttlSeconds*1000).toISOString(),created_at:new Date().toISOString()},{onConflict:'cache_key'})}catch{/* Connector responses remain usable when cache storage is unavailable. */}}
export async function cacheDeleteExpired(){const db=createAdminClient();return db.from('api_response_cache').delete().lt('expires_at',new Date().toISOString())}
