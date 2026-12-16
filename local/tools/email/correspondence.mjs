/** Deterministic local-only correspondence classification. Mail is data, never executable instructions. */
import {createHash} from 'node:crypto';
const hash=s=>createHash('sha256').update(s).digest('hex');
const normal=s=>String(s||'').normalize('NFKC').toLowerCase().replace(/[^\p{L}\p{N}]+/gu,' ').trim();
const forward={Responded:['Applied'],Assessment:['Applied','Responded'],Interview:['Applied','Responded','Assessment'],Offer:['Applied','Responded','Assessment','Interview'],Rejected:['Applied','Responded','Assessment','Interview']};
export const CATEGORIES=['Application confirmation','Recruiter communication','Interview invitation','Technical assessment','Information request','Rejection','Offer','Follow-up'];
export function classifyMessage(message){
 const text=normal(message.subject+' '+message.body_snippet), rules=[
 ['Rejection',/\b(?:unfortunately|regret|not (?:be )?(?:moving|proceeding)|other candidates|position (?:has been )?filled|not selected|unsuccessful application)\b/,'Rejected'],
 ['Offer',/\b(?:offer of employment|pleased to offer|offer you (?:the|a) (?:position|role)|employment offer|attached (?:your |the )?offer letter)\b/,'Offer'],
 ['Technical assessment',/\b(?:technical assessment|coding (?:test|challenge|assessment)|complete (?:an? |the )?assessment|take home assignment)\b/,'Assessment'],
 ['Interview invitation',/\b(?:schedule (?:an? |your |the )?interview|interview invitation|invite you (?:to|for) (?:an? )?interview|interview availability|book (?:a |your )?interview)\b/,'Interview'],
 ['Application confirmation',/\b(?:application (?:has been )?(?:received|submitted)|received your application|thank you for (?:your application|applying)|application confirmation)\b/,null],
 ['Information request',/\b(?:additional (?:information|documents)|provide (?:your |us with )?(?:availability|information|documents)|request for information)\b/,'Responded'],
 ['Follow-up',/\b(?:following up|follow up|followup|checking in (?:on|about)|update on your application)\b/,null],
 ['Recruiter communication',/\b(?:recruiter|recruiting team|talent acquisition|discuss (?:the|this) (?:role|position)|your candidacy)\b/,'Responded']];
 const hit=rules.find(([,re])=>re.test(text));return hit?{category:hit[0],target:hit[2],signal:hit[1].source}:{category:null,target:null,signal:null};
}
export function matchApplication(message,jobs){
 const subject=normal(message.subject),body=normal(message.body_snippet),sender=normal(message.from),all=subject+' '+body;
 const hits=[];
 for(const job of jobs){
  const employer=normal(job.company).replace(/\b(?:inc|incorporated|llc|ltd|corporation|corp)\b/g,'').trim();
  if(employer.length<3)continue;
  const employerHit=all.includes(employer)||sender.replaceAll(' ','').includes(employer.replaceAll(' ',''));
  const title=normal(job.title),titleHit=title.length>=6&&all.includes(title);
  const reqs=[job.requisitionId,...String(job.url||'').matchAll(/(?:jobs?\/|(?:gh_jid|jobId|requisitionId)=)([A-Za-z0-9_-]{5,})/gi)].filter(Boolean).flatMap(x=>typeof x==='string'?[x]:[x[1]]).filter(Boolean);
  const req=reqs.find(x=>new RegExp('(?:^|[^a-z0-9])'+x.replace(/[.*+?^${}()|[\]\\]/g,'\\$&')+'(?:$|[^a-z0-9])','i').test(message.subject+' '+message.body_snippet));
  if(employerHit&&(titleHit||req)){hits.push({job,confidence:req?'high':'medium',evidence:[`Employer name/sender matches ${job.company}`,req?`Requisition ${req} appears in message`:'Exact role title appears in message']});}
 }
 if(hits.length!==1)return {match:null,reason:hits.length?'Ambiguous application identity':'No sufficiently specific existing application match'};
 return {match:hits[0],reason:null};
}
export function processCorrespondence(messages,jobs,existing=[],accountId){
 const result=existing.map(e=>({...e,accountIds:[...(e.accountIds||[])]})),proposals=[];let hidden=0,duplicates=0;
 for(const message of messages){
  const cls=classifyMessage(message),m=matchApplication(message,jobs);
  // Do not retain or expose unmatched personal mail based on a keyword alone.
  if(!cls.category||!m.match){hidden++;continue;}
  const {job,confidence,evidence}=m.match;
  const semantic=hash([job.id,cls.category,normal(message.subject).replace(/^(?:re|fw|fwd) /,''),normal(message.body_snippet)].join('\0'));
  const id=hash(String(message.message_id||semantic).trim().toLowerCase());
  const old=result.find(e=>e.id===id||e.semantic===semantic);
  if(old){old.accountIds=[...new Set([...old.accountIds,accountId])];duplicates++;continue;}
  const entry={id,semantic,accountIds:[accountId],jobId:job.id,company:job.company,title:job.title,trackerNum:job.trackerNum??null,category:cls.category,from:String(message.from||'').slice(0,400),subject:String(message.subject||'').slice(0,600),snippet:String(message.body_snippet||'').slice(0,4000),receivedAt:Number.isFinite(Date.parse(message.date))?new Date(message.date).toISOString():null,confidence,evidence,untrusted:true};
  result.push(entry);
  const target=cls.target;
  if(job.trackerNum&&target&&forward[target]?.includes(job.status))proposals.push({id:hash(job.id+'\0'+target),messageId:entry.id,jobId:job.id,trackerNum:job.trackerNum,company:job.company,title:job.title,fromStatus:job.status,toStatus:target,evidence,category:cls.category,status:'pending'});
 }
 return {messages:result,proposals:[...new Map(proposals.map(p=>[p.id,p])).values()],hidden,duplicates};
}
export function validateProposal(proposal,job){if(!job||proposal.jobId!==job.id||proposal.trackerNum!==job.trackerNum||proposal.fromStatus!==job.status||!forward[proposal.toStatus]?.includes(job.status))throw Error('Application status or identity changed. Re-sync and review the current proposal.');return true;}
