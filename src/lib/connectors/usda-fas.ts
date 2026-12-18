import 'server-only'
import {fetchRetry} from './http'
import {cacheGet,cacheSet} from './cache'
import {connectorSecret,recordUsage} from './usage'
const paths={gats_release:'/api/gats/datareleasedates',esr_release:'/api/esr/datareleasedates',psd_commodities:'/api/psd/commodities'} as const
export type UsdaDataset=keyof typeof paths
export async function fetchUsda(dataset:UsdaDataset,userId?:string){const path=paths[dataset],key=`usda_fas:${dataset}`;const cached=await cacheGet<unknown>(key);if(cached)return{mode:'cached',data:cached};const apiKey=await connectorSecret(userId,'usda_fas','USDA_FAS_API_KEY');if(!apiKey)return{mode:'fallback',data:[],message:'Configure a USDA FAS api.data.gov key to load forecasts.'};try{const url=new URL(path,'https://api.fas.usda.gov');url.searchParams.set('api_key',apiKey);const r=await fetchRetry(url);if(!r.ok)throw new Error(`USDA FAS ${r.status}`);const data=await r.json();await cacheSet(key,'usda_fas',data,6*3600);await recordUsage({userId,provider:'usda_fas',endpoint:path,creditsUsed:1,statusCode:r.status});return{mode:'live',data}}catch{return{mode:'fallback',data:[],message:'USDA FAS is temporarily unavailable.'}}}
export {paths as usdaPaths}
