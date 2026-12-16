/** Deterministic document preflight. No model, network or submission calls. */
import {readFileSync,existsSync,realpathSync} from 'node:fs';
import {resolve,relative,join,basename,isAbsolute} from 'node:path';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import * as yaml from 'js-yaml';
const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
const factCache=new Map();
export function documentFactConflict(root,d){
 let profile;try{profile=yaml.load(readFileSync(join(root,'config/profile.yml'),'utf8'));}catch(e){if(e.code==='ENOENT')return '';throw Error('Verified profile is unreadable. Review before uploading.');}
 const month=profile?.internship_eligibility?.graduation_month;if(!month)return '';
 if(!/^\d{4}-(0[1-9]|1[0-2])$/.test(month))return 'Verified graduation month is invalid. Review before uploading.';
 const cacheKey=d.docxHash+':'+month;if(factCache.has(cacheKey))return factCache.get(cacheKey);
 const text=execFileSync('unzip',['-p',resolve(root,d.docx),'word/document.xml'],{encoding:'utf8',maxBuffer:4000000,windowsHide:true}).replace(/<[^>]+>/g,'');
 const match=text.match(/Expected\s*(January|February|March|April|May|June|July|August|September|October|November|December)\s*(20\d\d)/i);
 const months=['january','february','march','april','may','june','july','august','september','october','november','december'];
 const actual=match?match[2]+'-'+String(months.indexOf(match[1].toLowerCase())+1).padStart(2,'0'):null;
 const reason=actual&&actual!==month?'Document graduation date conflicts with the confirmed profile. Edit, synchronize and approve a new revision.':'';factCache.set(cacheKey,reason);return reason;
}
export function readMaterialJSON(root,path,fallback){try{return JSON.parse(readFileSync(join(root,path),'utf8'));}catch(e){if(e.code==='ENOENT'&&fallback!==undefined)return fallback;throw Error('Document state is unreadable: '+path);}}
function bytesAt(root,path){const real=realpathSync(resolve(root,path)),rel=relative(realpathSync(root),real);if(!rel||rel.startsWith('..')||isAbsolute(rel))throw Error('Document path is outside the private workspace');return readFileSync(real);}
export function qualityApprovalState(root,d){
 const policy=readMaterialJSON(root,'local/app/quality-policy.json',{});if(!policy.required)return {allowed:true};
 const registry=readMaterialJSON(root,'local/app/master-registry.json',null),master=registry?.[d.kind]?.docx||d.masterDocx;
 if(registry)for(const format of ['docx','pdf']){const path=registry[d.kind]?.[format];if(path&&hash(bytesAt(root,path))!==registry[d.kind][format+'Hash'])return {allowed:false,reason:'Active master integrity changed; restore its verified bytes before upload.'};}
 const opportunities=readMaterialJSON(root,'local/app/opportunities.json',[]),jd=opportunities.find(o=>o.url===d.url)?.description||'';
 const key=hash(JSON.stringify([d.id,d.docxHash,d.pdfHash,master,hash(bytesAt(root,master)),hash(readFileSync(join(root,'cv.md'))),hash(readFileSync(join(root,'config/profile.yml'))),hash(jd),d.company,d.title]));
 const audit=readMaterialJSON(root,'local/app/quality-audits.json',{})[d.id];
 if(!audit||audit.key!==key)return {allowed:false,reason:'Run the quality auditor for the current document, master and posting before upload.'};
 if(audit.status==='blocked')return {allowed:false,reason:'Quality audit has unresolved errors. Correct the document and audit again.'};
 return {allowed:true};
}
export function approvedDocumentState(root,d){
 try{
  if(existsSync(join(root,'local/recovery.lock')))return {approved:false,reason:'Wait for verified restoration to finish before uploading.'};
  if(!d.docxHash||!d.pdfHash||hash(bytesAt(root,d.docx))!==d.docxHash||hash(bytesAt(root,d.pdf))!==d.pdfHash)return {approved:false,reason:'Files changed or are missing. Synchronize and review again.'};
  if(d.editPath&&hash(bytesAt(root,d.editPath))!==d.docxHash)return {approved:false,reason:'Word edits are waiting for PDF synchronization.'};
  if(d.sourceDocxHash&&d.sourceDocxHash!==d.docxHash)return {approved:false,reason:'The PDF does not correspond to this Word version.'};
  if(d.syncError)return {approved:false,reason:d.syncError};
  const quality=qualityApprovalState(root,d);if(!quality.allowed)return {approved:false,reason:quality.reason};
  const conflict=documentFactConflict(root,d);if(conflict)return {approved:false,reason:conflict};
  return {approved:d.status==='approved',reason:d.status==='approved'?'':'Review and approve the latest version.'};
 }catch{return {approved:false,reason:'Files are unavailable. Synchronize and review again.'};}
}
export function documentJobId(root,{reportNum,url,jobId}={}){
 const docs=readMaterialJSON(root,'local/app/documents.json',{documents:[]}).documents;
 const matches=docs.filter(d=>jobId?d.jobId===jobId:reportNum?String(Number(d.reportNum))===String(Number(reportNum)):url?d.url===url:false);
 const ids=[...new Set(matches.map(d=>d.jobId))];return ids.length===1?ids[0]:null;
}
export function buildUploadPlan(root,jobId,override){
 let files=[],errors=[],requirements={};
 try{
  requirements=override??readMaterialJSON(root,'local/app/upload-requirements.json',{})[jobId]??{};
  const docs=readMaterialJSON(root,'local/app/documents.json',{documents:[]}).documents;
  if(!Array.isArray(docs)||!requirements||typeof requirements!=='object')throw Error('Invalid document catalog or employer requirements');
  for(const kind of ['resume','cover']){
   const label=kind==='resume'?'Résumé':'Cover letter',rule=requirements[kind]??{},format=rule.format??'pdf';
   if(kind==='cover'&&rule.include===false)continue;
   if(!['pdf','docx','both'].includes(format))throw Error('Unsupported file format for '+label);
   if(format!=='pdf'&&!(typeof rule.evidence==='string'&&rule.evidence.trim()))throw Error(label+': record the employer instruction requiring '+format.toUpperCase()+'.');
   const choices=docs.filter(d=>d.jobId===jobId&&d.kind===kind).sort((a,b)=>b.revision-a.revision),d=choices[0];
   if(!d){errors.push(label+': no current document.');continue;}
   if(choices[1]?.revision===d.revision){errors.push(label+': ambiguous current version.');continue;}
   const state=approvedDocumentState(root,d);
   if(!state.approved){errors.push(label+' v'+d.revision+': '+state.reason);continue;}
   for(const ext of format==='both'?['pdf','docx']:[format])files.push({documentId:d.id,kind,label,revision:d.revision,format:ext,name:basename(d.docx).replace(/\.docx$/i,'.'+ext),path:d[ext],sha256:d[ext+'Hash'],approvedAt:d.approvedAt??null});
  }
 }catch(e){errors.push(e.message);}
 const token=hash(JSON.stringify({jobId,requirements,files,errors}));
 return {jobId,requirements,files,errors,ready:errors.length===0&&files.length>0,token};
}
export function validatedUploadPayloads(root,jobId,expectedToken){
 const plan=buildUploadPlan(root,jobId);
 if(!plan.ready)throw Error(plan.errors.join(' '));
 if(expectedToken!==plan.token)throw Error('Upload selection changed since review. Review the exact files again.');
 const payloads=plan.files.map(f=>{const buffer=bytesAt(root,f.path);if(hash(buffer)!==f.sha256)throw Error('Document changed while preparing uploads');return {...f,buffer};});
 if(buildUploadPlan(root,jobId).token!==expectedToken)throw Error('Document approval changed while preparing uploads');
 return payloads;
}
/** Select a single upload control per document, except explicitly required format-specific controls. */
export function uploadFieldAssignments(files,fields){
 const result=[],used=new Set();
 for(const kind of ['resume','cover']){
  const chosen=files.filter(f=>f.kind===kind);if(!chosen.length)continue;
  const candidates=fields.filter(f=>{if(f.type!=='file')return false;const text=[f.label,f.nativeId,f.nativeName].filter(Boolean).join(' '),resume=/résumé|resume|\bcv\b|curriculum/i.test(text),cover=/cover[ _-]?letter/i.test(text);return kind==='resume'?resume&&!cover:cover&&!resume;});
  if(!candidates.length)throw Error('No unambiguous '+kind+' upload field. Review employer requirements before attaching files.');
  const named=f=>candidates.find(c=>new RegExp(f.format==='pdf'?'pdf':'docx|word','i').test(c.label));
  const separate=chosen.length===2&&named(chosen[0])&&named(chosen[1])&&named(chosen[0]).id!==named(chosen[1]).id;
  const groups=separate?chosen.map(f=>({meta:named(f),files:[f]})):[{meta:chosen.length===1?(named(chosen[0])||candidates[0]):candidates[0],files:chosen}];
  for(const group of groups){if(used.has(group.meta.id))throw Error('Two documents cannot share one upload field');used.add(group.meta.id);result.push({fieldId:group.meta.id,label:group.meta.label,kind,files:group.files});}
 }
 return result;
}
export function acceptsUploadFormat(accept,format){
 if(!accept?.trim())return true;
 const types=accept.toLowerCase().split(',').map(x=>x.trim());
 return types.includes('*/*')||types.includes('.'+format)||types.includes(format==='pdf'?'application/pdf':'application/vnd.openxmlformats-officedocument.wordprocessingml.document')||types.includes('application/*');
}
