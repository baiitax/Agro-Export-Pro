import {redirect} from 'next/navigation'
import {CircleHelp,Bell} from 'lucide-react'
import {createClient} from '@/lib/supabase/server'
import {SideNav} from '@/components/SideNav'
import {SignOutButton} from '@/components/SignOutButton'
export default async function DashboardLayout({children}:{children:React.ReactNode}){if(!process.env.NEXT_PUBLIC_SUPABASE_URL||!process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY)redirect('/login');const supabase=await createClient();const{data:{user}}=await supabase.auth.getUser();if(!user)redirect('/login');return <div className="app"><SideNav/><main className="main"><header className="topbar"><div className="crumb">Workspace <span style={{color:'#536158'}}> / </span> AgroExport Finder Pro</div><div className="top-actions"><span style={{fontSize:11,color:'#89978e'}}>{user.email||'Authenticated workspace'}</span><CircleHelp size={16} color="#829188"/><Bell size={16} color="#829188"/><div className="avatar">{(user.email?.[0]||'A').toUpperCase()}</div><SignOutButton/></div></header>{children}</main></div>}
