import {randomUUID} from 'node:crypto'
export type MimeAttachment={filename:string;contentType:string;data:Buffer|string}
export type MimeInput={from:string;to:string|string[];cc?:string[];subject:string;text:string;html?:string;attachments?:MimeAttachment[];inReplyTo?:string|null;references?:string|null;listUnsubscribe?:string|null;messageId?:string}
const enc=(s:string)=>Buffer.from(s,'utf8').toString('base64')
const b64url=(s:string|Buffer)=>Buffer.from(s).toString('base64').replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'')
const clean=(s:string)=>s.replace(/[\r\n]+/g,' ').trim()
const subjectHeader=(s:string)=>`=?UTF-8?B?${enc(clean(s))}?=`
export function buildMimeMessage(input:MimeInput){
 const id=input.messageId||`<${randomUUID()}@agroexport.local>`;const altBoundary=`alt_${randomUUID().replace(/-/g,'')}`;const mixedBoundary=`mix_${randomUUID().replace(/-/g,'')}`
 const headers=[`From: ${clean(input.from)}`,`To: ${(Array.isArray(input.to)?input.to:[input.to]).map(clean).join(', ')}`];if(input.cc?.length)headers.push(`Cc: ${input.cc.map(clean).join(', ')}`)
 headers.push(`Subject: ${subjectHeader(input.subject)}`,`Date: ${new Date().toUTCString()}`,`Message-ID: ${id}`,'MIME-Version: 1.0');if(input.inReplyTo)headers.push(`In-Reply-To: ${clean(input.inReplyTo)}`);if(input.references)headers.push(`References: ${clean(input.references)}`);if(input.listUnsubscribe)headers.push(`List-Unsubscribe: <${clean(input.listUnsubscribe)}>`,'List-Unsubscribe-Post: List-Unsubscribe=One-Click')
 const alt=[`Content-Type: multipart/alternative; boundary="${altBoundary}"`,'',`--${altBoundary}`,'Content-Type: text/plain; charset=UTF-8','Content-Transfer-Encoding: base64','',enc(input.text),`--${altBoundary}`,'Content-Type: text/html; charset=UTF-8','Content-Transfer-Encoding: base64','',enc(input.html||input.text.replace(/\n/g,'<br>')),`--${altBoundary}--`].join('\r\n')
 let body=alt
 if(input.attachments?.length){const parts=[`Content-Type: multipart/mixed; boundary="${mixedBoundary}"`,'',`--${mixedBoundary}`,alt];for(const a of input.attachments){const bytes=typeof a.data==='string'?Buffer.from(a.data,'base64'):a.data;const filename=clean(a.filename).replace(/["\\]/g,'_');parts.push(`--${mixedBoundary}`,`Content-Type: ${clean(a.contentType)}; name="${filename}"`,'Content-Transfer-Encoding: base64',`Content-Disposition: attachment; filename="${filename}"`,'',bytes.toString('base64').replace(/.{1,76}/g,'$&\r\n').trim())}parts.push(`--${mixedBoundary}--`);body=parts.join('\r\n')}
 const mime=`${headers.join('\r\n')}\r\n\r\n${body}`
 return{mime,raw:b64url(mime),messageId:id}
}
export function makeReferences(previous:string|null,replyTo:string|null){const values=[...(previous||'').match(/<[^>]+>/g)||[],...(replyTo?[replyTo]:[])];return[...new Set(values)].join(' ')}
export{b64url}
