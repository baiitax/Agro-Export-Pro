import type {ButtonHTMLAttributes} from 'react'
import {cn} from '@/lib/utils'
type Props=ButtonHTMLAttributes<HTMLButtonElement>&{variant?:'default'|'outline'|'ghost';size?:'default'|'sm'}
export function Button({variant='default',size='default',className='',...props}:Props){const variantClass=variant==='default'?'primary':variant==='ghost'?'ghost':'';const sizeClass=size==='sm'?'small':'';return <button className={cn('btn',variantClass,sizeClass,className)} {...props}/>}
