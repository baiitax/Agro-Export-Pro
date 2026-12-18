'use client'
import {LogOut} from 'lucide-react'
import {useRouter} from 'next/navigation'
import {createClient} from '@/lib/supabase/browser'
import {Button} from '@/components/ui/button'
export function SignOutButton(){const router=useRouter();async function out(){await createClient().auth.signOut();router.replace('/login');router.refresh()}return <Button size="sm" variant="ghost" onClick={out}><LogOut size={13}/> Sign out</Button>}
