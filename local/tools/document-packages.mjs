import {pythonPath} from './runtime-paths.mjs';
import { auditDocument } from './quality-auditor.mjs';
import { verifiedProfile,graduationLabel } from './verified-profile.mjs';
/** Word masters are the design authority. This path makes no AI/network calls. */
import { readFileSync,writeFileSync,copyFileSync,existsSync,mkdirSync,readdirSync,rmSync,renameSync } from 'node:fs';
import { join,basename,dirname } from 'node:path';
import { homedir } from 'node:os';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { approvedDocumentState, buildUploadPlan, validatedUploadPayloads, readMaterialJSON } from '../../lib/approved-materials.mjs';
import { getCareerOpsRoot } from '../../path-resolver.mjs';
import { readJSON,writeJSON,settings } from './operation.mjs';
const ROOT=getCareerOpsRoot(),MANIFEST='local/app/documents.json';
const runtime=join(homedir(),'.cache/codex-runtimes/codex-primary-runtime/dependencies');
const PYTHON=pythonPath();
const skillBase=join(homedir(),'.codex/plugins/cache/openai-primary-runtime/documents');
function renderer(){if(process.env.APPLYSPACE_PORTABLE==='1'||!existsSync(skillBase))return join(ROOT,'local/tools/render-word.py');const version=readdirSync(skillBase).sort((a,b)=>b.localeCompare(a,undefined,{numeric:true})).find(v=>existsSync(join(skillBase,v,'skills/documents/render_docx.py')));if(!version)throw Error('Bundled Word renderer unavailable');return join(skillBase,version,'skills/documents/render_docx.py');}
const relative=p=>p.startsWith(ROOT+'/')?p.slice(ROOT.length+1):p;
const absolute=p=>typeof p==='string'?(p.startsWith('/')?p:join(ROOT,p)):p;
export const fileHash=p=>createHash('sha256').update(readFileSync(absolute(p))).digest('hex');
export function verifyMasters(){const checksum=join(ROOT,'local/masters.sha256');const lines=existsSync(checksum)?readFileSync(checksum,'utf8').trim().split('\n').filter(Boolean):[];const verified=Object.fromEntries(lines.map(line=>{const [,hash,name]=line.match(/^([a-f0-9]{64})\s+\*?(.+)$/)||[];if(!name||fileHash(name)!==hash)throw Error('Original master changed or unavailable. Restore a verified original before generating documents.');return [name,{path:join(ROOT,name),hash}];}));
 const registry=readMaterialJSON(ROOT,'local/app/master-registry.json',null);if(registry)for(const kind of ['resume','cover'])for(const format of ['docx','pdf']){const path=registry[kind]?.[format];if(path){if(fileHash(path)!==registry[kind][format+'Hash'])throw Error('Active master integrity check failed');verified[path]={path:join(ROOT,path),hash:registry[kind][format+'Hash']};}}return verified;}
const masters=(job)=>{const all=verifyMasters(),registry=readMaterialJSON(ROOT,'local/app/master-registry.json',null);if(!registry?.resume?.docx||!registry?.cover?.docx)throw Error('Import and verify DOCX source masters for both résumé and cover letter before tailoring. PDF-only originals remain unchanged.');const selected={resume:all[registry.resume.docx],cover:all[registry.cover.docx]},library=readMaterialJSON(ROOT,'local/app/master-library.json',{items:[],assignments:{}});for(const kind of ['resume','cover']){const id=library.assignments?.[job?.id]?.[kind];if(id){const m=library.items.find(m=>m.id===id&&m.kind===kind);if(!m?.docx||fileHash(m.docx)!==m.docxHash)throw Error('Selected application master changed or is unavailable.');selected[kind]={path:absolute(m.docx),hash:m.docxHash};}}return selected;};
function runPython(script,plan,path){if(process.env.APPLYSPACE_PORTABLE==='1'&&script==='local/tools/master-docx.py')script='local/tools/portable-master-docx.py';writeFileSync(path,JSON.stringify(plan,null,2));return JSON.parse(execFileSync(PYTHON,[join(ROOT,script),path],{cwd:ROOT,encoding:'utf8',timeout:30000}));}
function fontConfiguration(){
 const system='/System/Library/Fonts/Supplemental';
 if(process.env.APPLYSPACE_PORTABLE!=='1')for(const file of ['Times New Roman.ttf','Times New Roman Bold.ttf','Times New Roman Italic.ttf','Times New Roman Bold Italic.ttf'])if(!existsSync(join(system,file)))throw Error('Original Times New Roman font unavailable. PDF generation stopped instead of substituting fonts.');
 const appFonts=join(runtime,'native/libreoffice-headless/libreoffice/LibreOfficeDev.app/Contents/Resources/fonts/truetype');
 const esc=v=>v.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
 const config=join(ROOT,'local/app/document-fonts.conf');
 writeFileSync(config,'<?xml version="1.0"?><!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd"><fontconfig><dir>'+esc(system)+'</dir><dir>'+esc(appFonts)+'</dir><cachedir>'+esc(join(ROOT,'local/app/font-cache'))+'</cachedir></fontconfig>');return config;
}
function render(docx,folder,maxPages){
 mkdirSync(folder,{recursive:true});
 execFileSync(PYTHON,[renderer(),docx,'--output_dir',folder,'--emit_pdf'],{cwd:ROOT,encoding:'utf8',timeout:120000,env:{...process.env,FONTCONFIG_FILE:fontConfiguration(),PATH:join(runtime,'bin/override')+':'+join(runtime,'python/bin')+':'+process.env.PATH}});
 const pdf=join(folder,basename(docx).replace(/\.docx$/i,'.pdf'));
 const info=JSON.parse(execFileSync(PYTHON,['-c','from pypdf import PdfReader; import sys,json; r=PdfReader(sys.argv[1]);print(json.dumps({"fonts":sorted(set(str(f.get_object().get("/BaseFont","")) for p in r.pages for f in p["/Resources"].get("/Font",{}).get_object().values())),"pages":len(r.pages),"text":"\\n".join(p.extract_text() or "" for p in r.pages)}))',pdf],{encoding:'utf8'}));
 if(info.pages>maxPages||info.pages<1)throw Error(`Document renders to ${info.pages} pages; limit ${maxPages}. Inspect the retained draft. Formatting was not compressed.`);
 if(process.env.APPLYSPACE_PORTABLE==='1'){
  const fonts=JSON.parse(execFileSync(PYTHON,[join(ROOT,'local/tools/source-fonts.py'),docx],{encoding:'utf8',timeout:15000}));
  const norm=v=>v.replace(/^\//,'').replace(/^[A-Z]{6}\+/,'').replace(/[^a-z0-9]/gi,'').toLowerCase();
  const suffixes=new Set(['','mt','ps','psmt','regular','bold','italic','bolditalic','boldmt','italicmt','bolditalicmt','psboldmt','psitalicmt','psbolditalicmt']);
  if(info.fonts.some(f=>!fonts.some(name=>norm(f).startsWith(norm(name))&&suffixes.has(norm(f).slice(norm(name).length)))))throw Error('A rendered font differs from the source font. Install the licensed source fonts and review the retained draft; fonts were not silently substituted.');
 }else if(!info.fonts.some(f=>f.includes('TimesNewRoman'))||info.fonts.some(f=>!f.includes('TimesNewRoman')&&!f.includes('OpenSymbol')))throw Error('PDF font substitution detected; draft retained for inspection.');
 if(!info.text.includes(verifiedProfile(ROOT).candidate?.full_name||'__UNVERIFIED_CANDIDATE__'))throw Error('Rendered document lacks candidate identity');
 return {pdf,pages:info.pages};
}
function masterPreview(kind,master){const registry=readMaterialJSON(ROOT,'local/app/master-registry.json',null);if(kind==='resume'&&registry?.resume.pdf&&fileHash(registry.resume.docx)===master.hash)return absolute(registry.resume.pdf);const dir=join(ROOT,'local/app/master-previews',kind+'-'+master.hash.slice(0,12)+'-tnr-v2'),dest=join(dir,'original.pdf');if(!existsSync(dest)){const rendered=render(master.path,dir,process.env.APPLYSPACE_PORTABLE==='1'?20:kind==='resume'?2:1);copyFileSync(rendered.pdf,dest);}return dest;}
export function documentProfile(job){const t=`${job.title} ${job.industry||''} ${job.company}`;if(/intern|co-op|graduate/i.test(job.title))return 'internship';if(/health|clinical|medical|bio|research|pharma/i.test(t))return 'healthcare';if(/financ|bank|risk|credit|investment|portfolio|coinbase|insurance/i.test(t))return 'finance';return 'technology';}
function withLock(fn){if(existsSync(join(ROOT,'local/recovery.lock')))throw Error('Wait for verified restoration to finish.');const dir=join(ROOT,'local/app/document.lock');if(existsSync(dir)){if(!existsSync(join(dir,'pid')))throw Error('A document writer is initializing; wait for it to finish.');let live=false;try{const pid=Number(readFileSync(join(dir,'pid'),'utf8'));if(pid>0){process.kill(pid,0);live=true;}}catch{}if(live)throw Error('A document action is already running. Wait for it to finish.');rmSync(dir,{recursive:true});}mkdirSync(dir);writeFileSync(join(dir,'pid'),String(process.pid));try{return fn();}finally{rmSync(dir,{recursive:true,force:true});}}
function catalog(){return readMaterialJSON(ROOT,MANIFEST,{documents:[],bulkPaused:true,mode:'conservative'});}
function save(c){writeJSON(MANIFEST,{...c,bulkPaused:true,mode:settings().documentCustomization||'conservative'});}
export function documentSnapshot(){return catalog().documents.map(d=>{const state=approvedDocumentState(ROOT,d);let stale=false;try{stale=fileHash(d.docx)!==d.docxHash||fileHash(d.pdf)!==d.pdfHash||Boolean(d.editPath&&fileHash(d.editPath)!==d.docxHash);}catch{stale=true;}return {...d,docx:absolute(d.docx),pdf:absolute(d.pdf),masterDocx:absolute(d.masterDocx),masterPdf:absolute(d.masterPdf),history:(d.history||[]).map(h=>({...h,docx:absolute(h.docx),pdf:absolute(h.pdf)})),status:stale?'edited':d.status,approved:state.approved,needsRefresh:stale||Boolean(d.syncError),syncMessage:state.reason};}).sort((a,b)=>a.company.localeCompare(b.company)||(a.kind==='resume'?-1:1));}
function preserveVersion(d){
 if(d.preserved&&fileHash(d.preserved.docx)===d.docxHash&&fileHash(d.preserved.pdf)===d.pdfHash)return {...d.preserved,status:d.status,approvedAt:d.approvedAt};
 if(fileHash(d.docx)!==d.docxHash||fileHash(d.pdf)!==d.pdfHash)throw Error('Original version bytes changed before archival. Existing files retained for review.');
 const folder=join(ROOT,'local/document-history',d.id,`v${d.revision}-${d.docxHash.slice(0,12)}-${d.pdfHash.slice(0,12)}`);mkdirSync(folder,{recursive:true});
 const record={revision:d.revision,docx:join(folder,basename(d.docx)),pdf:join(folder,basename(d.docx).replace(/\.docx$/i,'.pdf')),docxHash:d.docxHash,pdfHash:d.pdfHash,status:d.status,approvedAt:d.approvedAt};
 for(const ext of ['docx','pdf']){if(!existsSync(record[ext]))copyFileSync(d[ext],record[ext]);if(fileHash(record[ext])!==record[ext+'Hash'])throw Error('Private revision archive integrity check failed');}
 return record;
}
export function initializeDocumentHistory(){return withLock(()=>{const c=catalog();for(const d of c.documents)if(!d.preserved)d.preserved=preserveVersion(d);save(c);});}

function generateOne(job,kind,{mode=settings().documentCustomization||'conservative',sample=false,restore=false}={}){
 if(!['resume','cover'].includes(kind)||!/^[a-z0-9]+$/i.test(job.id))throw Error('Invalid document selector');
 const c=catalog(),existing=c.documents.filter(d=>d.jobId===job.id&&d.kind===kind);
 if(existing.length>1)throw Error('Multiple current documents exist for this application and kind. Review the document library before generating a new revision.');
 const previous=existing[0],id=previous?.id||job.id+'-'+kind;
 if(!sample&&!previous?.sample&&((job.workplaceAssessment?job.workplaceAssessment.state!=='verified'||job.workplaceAssessment.blocked:job.remote?.verdict!=='eligible')||job.expired||!job.reportNum))throw Error('Evaluate an active role with confirmed eligibility for your configured state before preparing an application. Sample drafts are review-only.');
 const master=masters(job)[kind];let revision=(previous?.revision||0)+1;while(existsSync(join(ROOT,'output/applications',job.id,kind+'-v'+revision)))revision++;
 const folder=join(ROOT,'output/applications',job.id,kind+'-v'+revision);mkdirSync(folder,{recursive:true});
 const stem=(kind==='resume'?'Resume':'Cover-Letter')+'-'+job.company.toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/-$/,'').slice(0,24),docx=join(folder,stem+'.docx');
 const result=runPython('local/tools/master-docx.py',{master:master.path,masterHash:master.hash,output:docx,kind,mode,profile:documentProfile(job),company:job.company,title:job.title,graduation:graduationLabel(),restore},join(folder,'tailoring-plan.json'));
 const registry=readMaterialJSON(ROOT,'local/app/master-registry.json',null),originalPDF=kind==='resume'&&(mode==='original'||restore)&&registry?.resume.pdf&&fileHash(registry.resume.docx)===master.hash?absolute(registry.resume.pdf):null;
 const preview=masterPreview(kind,master);const pageLimit=process.env.APPLYSPACE_PORTABLE==='1'?Number(execFileSync(PYTHON,['-c','from pypdf import PdfReader;import sys;print(len(PdfReader(sys.argv[1]).pages))',preview],{encoding:'utf8'})):kind==='resume'?2:1;
 const rendered=originalPDF?{pdf:originalPDF,pages:Number(execFileSync(PYTHON,['-c','from pypdf import PdfReader;import sys;print(len(PdfReader(sys.argv[1]).pages))',originalPDF],{encoding:'utf8'}))}:render(docx,join(folder,'render'),pageLimit),pdf=join(folder,stem+'.pdf');copyFileSync(rendered.pdf,pdf);
 const d={id,jobId:job.id,company:job.company,title:job.title,url:job.url,reportNum:job.reportNum||null,kind,mode,revision,status:'draft',sample:sample||previous?.sample||false,restored:restore,masterDocx:master.path,masterHash:master.hash,masterPdf:preview,docx,pdf,pages:rendered.pages,docxHash:fileHash(docx),sourceDocxHash:fileHash(docx),pdfHash:fileHash(pdf),changes:result.changes,updatedAt:new Date().toISOString(),history:[...(previous?.history||[]),...(previous?[preserveVersion(previous)]:[])]};
 try{d.auditStatus=auditDocument(ROOT,d,job).status;}catch(e){d.auditStatus='pending';d.auditError=e.message;}
 d.preserved=preserveVersion(d);c.documents=[...c.documents.filter(x=>x.id!==id),d];save(c);return d;
}
export function generateDocuments(job,options={}){return withLock(()=>{const kinds=options.kind?[options.kind]:['resume','cover'];return kinds.map(kind=>generateOne(job,kind,options));});}
export function restoreDocument(id,job){return withLock(()=>{const d=catalog().documents.find(d=>d.id===id);if(!d||d.jobId!==job.id)throw Error('Document not found');return generateOne(job,d.kind,{mode:'original',sample:d.sample,restore:true});});}
function syncRevision(c,d,source){
 verifyMasters();const before=fileHash(source),previous=preserveVersion(d);let revision=d.revision+1;
 while(existsSync(join(ROOT,'output/applications',d.jobId,d.kind+'-v'+revision)))revision++;
 const folder=join(ROOT,'output/applications',d.jobId,d.kind+'-v'+revision);mkdirSync(folder,{recursive:true});const docx=join(folder,basename(d.docx));copyFileSync(source,docx);
 const pageLimit=process.env.APPLYSPACE_PORTABLE==='1'?Number(execFileSync(PYTHON,['-c','from pypdf import PdfReader;import sys;print(len(PdfReader(sys.argv[1]).pages))',absolute(d.masterPdf)],{encoding:'utf8'})):d.kind==='resume'?2:1;
 const rendered=render(docx,join(folder,'render'),pageLimit),pdf=join(folder,basename(d.docx).replace(/\.docx$/i,'.pdf'));copyFileSync(rendered.pdf,pdf);
 if(fileHash(source)!==before)throw Error('Word changed during PDF synchronization. Waiting for the next saved version.');
 const diff=runPython('local/tools/master-docx.py',{action:'diff',master:d.masterDocx,output:docx},join(folder,'word-diff.json'));
 const updated={...d,editPath:d.editPath || source,revision,docx,pdf,pages:rendered.pages,docxHash:fileHash(docx),sourceDocxHash:fileHash(docx),pdfHash:fileHash(pdf),changes:diff.changes,status:'draft',updatedAt:new Date().toISOString(),history:[...(d.history||[]),previous]};
 try{updated.auditStatus=auditDocument(ROOT,updated).status;}catch(e){updated.auditStatus='pending';updated.auditError=e.message;}
 delete updated.approvedAt;delete updated.syncError;delete updated.preserved;updated.preserved=preserveVersion(updated);Object.assign(d,updated);delete d.approvedAt;delete d.syncError;save(c);return d;
}
export function beginDocumentEdit(id){return withLock(()=>{const c=catalog(),d=c.documents.find(d=>d.id===id);if(!d)throw Error('Document not found');verifyMasters();if(!d.preserved)d.preserved=preserveVersion(d);
 if(!d.editPath){const dir=join(ROOT,'local/document-edits',d.id,String(Date.now()));mkdirSync(dir,{recursive:true});d.editPath=join(dir,basename(d.docx));copyFileSync(d.docx,d.editPath);save(c);}return d.editPath;});}
export function refreshEditedDocument(id){return withLock(()=>{const c=catalog(),d=c.documents.find(d=>d.id===id);if(!d)throw Error('Document not found');return syncRevision(c,d,d.editPath||d.docx);});}
export function synchronizeEditedDocuments(){return withLock(()=>{const c=catalog();let count=0;for(const d of c.documents){try{const source=d.editPath||d.docx;if(fileHash(source)!==d.docxHash){syncRevision(c,d,source);count++;}}catch(e){d.syncError=e.message;save(c);}}return count;});}
export function approveDocument(id,expectedHash){return withLock(()=>{const c=catalog(),d=c.documents.find(d=>d.id===id);if(!d)throw Error('Document not found');verifyMasters();const state=approvedDocumentState(ROOT,{...d,status:'approved'});if(expectedHash!==`${d.docxHash}:${d.pdfHash}`||!state.approved)throw Error('Document changed since review. Synchronize and review both formats before approving.');d.preserved=preserveVersion(d);d.status='approved';d.approvedAt=new Date().toISOString();save(c);return d;});}
export function uploadPlans(){return [...new Set(catalog().documents.map(d=>d.jobId))].map(id=>buildUploadPlan(ROOT,id));}
export function configureUploadRequirement(jobId,kind,rule){if(!['resume','cover'].includes(kind)||!['pdf','docx','both'].includes(rule.format))throw Error('Invalid upload requirement');if(rule.format!=='pdf'&&!rule.evidence?.trim())throw Error('Quote the employer requirement before selecting DOCX or both formats.');const all=readMaterialJSON(ROOT,'local/app/upload-requirements.json',{});all[jobId]||={};all[jobId][kind]={format:rule.format,evidence:rule.evidence||'',include:kind==='resume'?true:rule.include!==false};writeJSON('local/app/upload-requirements.json',all);return buildUploadPlan(ROOT,jobId);}
export function exportUploadPackage(jobId,token,parent){const payloads=validatedUploadPayloads(ROOT,jobId,token);const stem='ApplySpace-'+jobId+'-'+Date.now()+'-'+token.slice(0,12),folder=join(parent,stem),pending=join(parent,'.'+stem+'.pending');mkdirSync(pending);for(const f of payloads)writeFileSync(join(pending,f.name),f.buffer);writeFileSync(join(pending,'Upload-manifest.json'),JSON.stringify(buildUploadPlan(ROOT,jobId),null,2));validatedUploadPayloads(ROOT,jobId,token);renameSync(pending,folder);return folder;}
