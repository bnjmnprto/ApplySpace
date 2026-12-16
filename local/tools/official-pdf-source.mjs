import {pythonPath} from './runtime-paths.mjs';
import {readFileSync,writeFileSync,mkdirSync,existsSync} from 'node:fs';import {createHash} from 'node:crypto';import {getCareerOpsRoot} from '../../path-resolver.mjs';
import {execFileSync} from 'node:child_process';import {homedir} from 'node:os';import {join} from 'node:path';
export async function readOfficialPDF(source) {
 const u=new URL(source.url);if(u.protocol!=='https:')throw Error('Official PDF source must use HTTPS.');
 const folder=join(getCareerOpsRoot(),'local/app/public-pdf-cache'),key=createHash('sha256').update(source.url).digest('hex'),cached=join(folder,key+'.pdf'),metadata=join(folder,key+'.json');let bytes,checkedAt;
 if(existsSync(cached)&&existsSync(metadata)){const m=JSON.parse(readFileSync(metadata,'utf8'));const candidate=readFileSync(cached);if(m.url===source.url&&Date.now()-Date.parse(m.checkedAt)<86400000&&createHash('sha256').update(candidate).digest('hex')===m.sha256){bytes=candidate;checkedAt=m.checkedAt;}}
 if(!bytes){const response=await fetch(source.url,{redirect:'error',signal:AbortSignal.timeout(30000),headers:{'User-Agent':'ApplySpace private career discovery; public employer documents only'}});if(!response.ok)throw Error('Official source refused HTTP '+response.status);bytes=Buffer.from(await response.arrayBuffer());checkedAt=new Date().toISOString();}
 if(bytes.length>10*1024*1024||!bytes.subarray(0,5).equals(Buffer.from('%PDF-')))throw Error('Official source is not a bounded PDF.');
 const python=pythonPath();
 const raw=execFileSync(python,['-c','from pypdf import PdfReader;import io,sys;r=PdfReader(io.BytesIO(sys.stdin.buffer.read()));print(chr(10).join(p.extract_text() or "" for p in r.pages))'],{input:bytes,encoding:'utf8',timeout:30000,maxBuffer:2000000});
 const text=raw.replace(/\s+/g,' ').trim();
 if(!text.includes(source.title.split(',')[0]))throw Error('Official PDF title differs from registered role; inspect it manually.');
 mkdirSync(folder,{recursive:true});writeFileSync(cached,bytes);writeFileSync(metadata,JSON.stringify({url:source.url,checkedAt,sha256:createHash('sha256').update(bytes).digest('hex')}));
 return {checkedAt,text:`# ${source.title}\n**Company:** ${source.company}\n**Location:** ${source.location}\n\n${text}`,closed:false};
}
