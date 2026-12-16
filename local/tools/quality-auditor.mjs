import {pythonPath} from './runtime-paths.mjs';
import {readFileSync,writeFileSync,existsSync,mkdirSync,renameSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {homedir} from 'node:os';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {documentFactConflict} from '../../lib/approved-materials.mjs';
import {verifiedProfile} from './verified-profile.mjs';
export const auditHash=v=>createHash('sha256').update(v).digest('hex');
const read=(root,path,missing)=>{try{return JSON.parse(readFileSync(join(root,path),'utf8'));}catch(e){if(e.code==='ENOENT')return missing;throw Error('Unreadable quality state: '+path);}};
export function auditEvidence(root,d,job={}) {
 const registry=read(root,'local/app/master-registry.json',null),master=registry?.[d.kind]?.docx||d.masterDocx;
 const opps=read(root,'local/app/opportunities.json',[]),jd=opps.find(o=>o.url===d.url)?.description||'';
 const cv=readFileSync(join(root,'cv.md'),'utf8'),profile=readFileSync(join(root,'config/profile.yml'),'utf8');
 return {key:auditHash(JSON.stringify([d.id,d.docxHash,d.pdfHash,master,auditHash(readFileSync(resolve(root,master))),auditHash(cv),auditHash(profile),auditHash(jd),job.company||d.company,job.title||d.title])),master,cv,jd,candidate:verifiedProfile(root).candidate};
}
export function auditDocument(root,d,job={}) {
 const evidence=auditEvidence(root,d,job),python=pythonPath();
 for(const format of ['docx','pdf'])if(auditHash(readFileSync(d[format]))!==d[format+'Hash'])throw Error('Document changed before quality review; synchronize first.');
 const result=JSON.parse(execFileSync(python,[join(root,'local/tools/quality-audit.py')],{input:JSON.stringify({document:d,master:resolve(root,evidence.master),cv:evidence.cv,jd:evidence.jd,candidate:evidence.candidate,job:{company:job.company||d.company,title:job.title||d.title}}),encoding:'utf8',timeout:45000,maxBuffer:4000000}));
 const spell=join(root,'local/tools/quality-language');
 if(existsSync(spell))try{const language=JSON.parse(execFileSync(spell,[],{input:result.text,encoding:'utf8',timeout:20000})),known=new Set((result.masterText+' '+evidence.cv+' '+(job.company||d.company)+' '+(job.title||d.title)).toLowerCase().match(/[\p{L}]+/gu)||[]);const originalLanguage=(result.masterText+' '+evidence.cv+' '+(job.company||d.company)+' '+(job.title||d.title)).toLowerCase();const words=language.spelling.filter(w=>!known.has(w.toLowerCase())&&!originalLanguage.includes(w.toLowerCase()));result.checks.push({label:'Spelling and grammar',status:words.length||language.grammarIssue?'warning':'pass',detail:words.length?'Review unfamiliar words: '+words.slice(0,20).join(', '):language.grammarIssue?'macOS suggests a grammar review. This is advisory, not a professional proofreading guarantee.':'macOS spelling/grammar assistance found no additional issue beyond master/profile terms.'});}catch{result.checks.push({label:'Spelling and grammar',status:'warning',detail:'Local linguistic checker unavailable; manual proofreading required.'});}
 else result.checks.push({label:'Spelling and grammar',status:'warning',detail:'Local linguistic checker not built; manual proofreading required.'});
 const conflict=documentFactConflict(root,d);result.checks.push({label:'Verified graduation date',status:conflict?'error':'pass',detail:conflict||'No conflict with the confirmed graduation month detected.'});
 delete result.text;delete result.masterText;
 const audit={...result,status:result.checks.some(c=>c.status==='error')?'blocked':result.checks.some(c=>c.status==='warning')?'review':'passed',key:evidence.key,documentId:d.id,jobId:d.jobId,docxHash:d.docxHash,pdfHash:d.pdfHash,revision:d.revision,checkedAt:new Date().toISOString(),master:evidence.master};
 const all=read(root,'local/app/quality-audits.json',{});all[d.id]=audit;const file=join(root,'local/app/quality-audits.json');mkdirSync(join(root,'local/app'),{recursive:true});writeFileSync(file+'.'+process.pid,JSON.stringify(all,null,2),{mode:0o600});renameSync(file+'.'+process.pid,file);return audit;
}
export function qualitySnapshot(root,documents) {const all=read(root,'local/app/quality-audits.json',{});return documents.map(d=>{const found=all[d.id];let current=false;try{current=found?.key===auditEvidence(root,d).key;}catch{}return {documentId:d.id,jobId:d.jobId,revision:d.revision,current,...(found||{}),status:current?found.status:'pending'};});}
