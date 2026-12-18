import type {HTMLAttributes} from 'react'
export function Badge({variant='default',className='',...props}:HTMLAttributes<HTMLSpanElement>&{variant?:'default'|'secondary'|'warning'}){return <span className={`pill ${variant==='secondary'?'gray':variant==='warning'?'amber':''} ${className}`.trim()} {...props}/>}
