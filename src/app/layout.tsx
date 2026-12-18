import './globals.css'
import type {Metadata} from 'next'
import {Providers} from '@/components/Providers'
export const metadata:Metadata={title:'AgroExport Finder Pro',description:'B2B agro-export market intelligence, buyer discovery and compliance.'}
export default function RootLayout({children}:{children:React.ReactNode}){return <html lang="en"><body><Providers>{children}</Providers></body></html>}
