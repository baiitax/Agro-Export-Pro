import type {HTMLAttributes} from 'react'
export function Card({className='',...props}:HTMLAttributes<HTMLDivElement>){return <div className={`card ${className}`.trim()} {...props}/>}
export function CardHeader({className='',...props}:HTMLAttributes<HTMLDivElement>){return <div className={`panel-title ${className}`.trim()} {...props}/>}
export function CardTitle({className='',...props}:HTMLAttributes<HTMLHeadingElement>){return <h3 className={`card-title ${className}`.trim()} {...props}/>}
export function CardDescription({className='',...props}:HTMLAttributes<HTMLParagraphElement>){return <p className={`card-sub ${className}`.trim()} {...props}/>}
export function CardContent({className='',...props}:HTMLAttributes<HTMLDivElement>){return <div className={className} {...props}/>}
