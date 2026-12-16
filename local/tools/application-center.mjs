import {remoteClassification} from './workflow-intelligence.mjs';
import { readFileSync,existsSync,writeFileSync,mkdirSync,renameSync,rmSync,statSync } from 'node:fs';
import { join } from 'node:path';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { recordDecision } from './advanced-intelligence.mjs';
import { readVault,writeVault,listAnswers,identityKey } from './answer-library.mjs';
import {parseStatusLog,foldObservations} from '../../funnel-velocity.mjs';
import * as yaml from 'js-yaml';
import { graduationLabel } from './verified-profile.mjs';
import { skillsIntelligence } from './skills-intelligence.mjs';
const submitted=['Applied','Responded','Assessment','Interview','Offer','Hired','Rejected'];
const digest=v=>createHash('sha256').update(JSON.stringify(v)).digest('hex');
const docCache=new Map();
export function atsSupport(url='') {
 let host='';try{const u=new URL(url);if(u.protocol!=='https:')throw Error();host=u.hostname;}catch{return {name:'Unknown',assisted:false,message:'A valid HTTPS employer URL is required.'};}
 if(/myworkdayjobs|myworkdaysite|icims|ultipro|ukg\./i.test(host))return {name:/workday/i.test(host)?'Workday':'Restricted platform',assisted:false,message:'Manual handoff. Authentication, CAPTCHA and restricted platform automation are not bypassed.'};
 const pair=[['Greenhouse',/greenhouse\.io$/],['Lever',/lever\.co$/],['Ashby',/ashbyhq\.com$/],['SmartRecruiters',/smartrecruiters\.com$/]].find(([,re])=>re.test(host));
 return {name:pair?.[0]||'Employer website',assisted:!!pair,message:pair?'Assisted field discovery is available where the live form permits it. Multi-step and custom controls may require manual completion.':'Open the employer site and use the reviewed package manually. Custom forms need live compatibility checks.'};
}
export function dayValue(text) {
 if(!text)return null;const clean=String(text).trim();
 // Never invent a year, day or timezone from a season or open-ended deadline.
 const iso=clean.match(/^(\d{4})-(\d{2})-(\d{2})(?:T.*)?$/);
 const named=clean.match(/^(January|February|March|April|May|June|July|August|September|October|November|December) (\d{1,2}),? (20\d\d)$/i);
 if(!iso&&!named)return null;
 const months=['january','february','march','april','may','june','july','august','september','october','november','december'];
 const year=Number(iso?.[1]||named[3]),month=iso?Number(iso[2]):months.indexOf(named[1].toLowerCase())+1,day=Number(iso?.[3]||named[2]);
 const d=new Date(Date.UTC(year,month-1,day));
 return d.getUTCFullYear()===year&&d.getUTCMonth()===month-1&&d.getUTCDate()===day?d.toISOString().slice(0,10):null;
}
export function jobReviewKey(job,profile,plan,description='',factsKey='') {return digest([identityKey(job),profile,plan?.token,job.report,job.score,job.remote,job.workplace,job.workplaceAssessment,job.eligibility,job.deadline,description,factsKey]);}
export function readiness(job,{plan,documents=[],review={},profile='unverified',description='',outdatedDocuments=[],outdatedEvaluation=false,factsKey='',now=new Date()}={}) {
 const key=jobReviewKey(job,profile,plan,description,factsKey),current=review.reviewKey===key,blockers=[];
 const done=submitted.includes(job.status);
 const qualificationsReviewed=current&&review.qualificationsReviewed===true,supportingReviewed=current&&review.supportingReviewed===true,finalReviewed=current&&review.finalReviewed===true;
 const remoteBlocked=job.workplaceAssessment?job.workplaceAssessment.blocked:remoteClassification(job.remote).state==='ineligible';const workplaceConfirmed=job.workplaceAssessment?job.workplaceAssessment.state==='verified'&&!job.workplaceAssessment.blocked:job.remote?.verdict==='eligible';
 const academicNeeded=['Internship','Graduate program'].includes(job.category)||outdatedEvaluation;
 if(!done){
 if(review.withdrawn||job.expired||job.archived||job.screenReason||['Discarded','SKIP'].includes(job.status))blockers.push('Opportunity requires review');
 if(job.score==null||!job.report)blockers.push('Evaluation pending');
 if(remoteBlocked||!workplaceConfirmed&&!(current&&review.remoteEvidence))blockers.push('Remote confirmation');
 if(['Internship','Graduate program'].includes(job.category)&&!(current&&review.academicEvidence))blockers.push('Graduation confirmation');
 if(outdatedEvaluation&&!(current&&review.academicEvidence)&&!blockers.includes('Graduation confirmation'))blockers.push('Graduation confirmation');
 if(!plan?.ready||outdatedDocuments.length)blockers.push('Documents approval');
 if(!current||!review.screeningReviewed)blockers.push('Screening answers required');
 if(!qualificationsReviewed)blockers.push('Qualifications review');
 if(!supportingReviewed)blockers.push('Supporting documents review');
 if(!finalReviewed)blockers.push('Final application review');
 }
 const deadline=dayValue(job.deadline||job.eligibility?.deadline),today=new Intl.DateTimeFormat('en-CA',{timeZone:'America/New_York'}).format(now);
 const days=deadline?Math.round((Date.parse(deadline)-Date.parse(today))/86400000):null;
 const labels=done?['Submitted']:blockers.length?[...blockers]:['Ready'];if(!done&&days!==null&&days>=0&&days<=7)labels.push('Deadline approaching');
 const deferredUntil=review.deferredUntil&&review.deferredUntil>today?review.deferredUntil:null;
 const item=(id,label,state,target,detail)=>({id,label,state,target,detail});
 const reviewedState=ok=>done?'not-applicable':ok?'complete':'incomplete';
 const checklist=[
 item('remote',job.workplace?.arrangement==='remote'?'Remote eligibility':'Workplace and geographic eligibility',done?'not-applicable':remoteBlocked?'blocked':workplaceConfirmed||current&&review.remoteEvidence?'complete':'incomplete','remote',job.workplaceAssessment?.reasons.join(' ')||job.remote?.text||'No employer evidence'),
 item('academic','Academic eligibility',!academicNeeded||done?'not-applicable':current&&review.academicEvidence?'complete':'incomplete','academic',academicNeeded?'Confirmed graduation '+profile+'. Enrollment, return-to-school and degree requirements require separate review.':'Not an internship or graduate program'),
 item('qualifications','Required qualifications',!job.report&&!done?'blocked':reviewedState(qualificationsReviewed),'qualifications','Review required and preferred qualifications against source-backed experience; a fit score is not confirmation.'),
 ...['resume','cover'].map(kind=>{const d=documents.find(d=>d.kind===kind);const excluded=plan?.requirements?.[kind]?.include===false;return item(kind,kind==='resume'?'Résumé approval':'Cover letter approval',done||excluded?'not-applicable':d?.approved&&!d.needsRefresh&&!outdatedDocuments.length?'complete':'incomplete','documents',excluded?'Employer requirement explicitly omits this document':d?'Current revision requires valid approval and matching PDF/DOCX':'No current document prepared');}),
 item('screening','Screening questions',reviewedState(current&&review.screeningReviewed),'screening','Employer questions and sensitive answers require personal review.'),
 item('supporting','Required supporting documents',reviewedState(supportingReviewed),'supporting','Confirm employer requirements. Additional required files must be handled manually; do not mark reviewed while missing.'),
 item('final','Final application review',reviewedState(finalReviewed),'final','Review the current posting, answers and exact approved file list before proceeding.')];
 return {withdrawn:review.withdrawn===true,withdrawnAt:review.withdrawnAt||null,checklist,qualificationsReviewed,supportingReviewed,finalReviewed,jobId:job.id,key,labels,blockers,ready:!done&&!blockers.length,submitted:done,deadline,days,profile,screeningReviewed:current&&!!review.screeningReviewed,remoteEvidence:current?review.remoteEvidence||'':'',academicEvidence:current?review.academicEvidence||'':'',staleReview:!!review.reviewKey&&!current,outdatedDocuments,outdatedEvaluation,deferredUntil,skipped:!!review.skipped,priority:(done?-10000:0)+(days!==null&&days>=0&&days<=7?500:0)+(blockers.length===0?300:0)+(job.score||0)*20-blockers.length*5,ats:atsSupport(job.url)};
}
export function buildApplicationCenter(root,jobs,documents,plans,opportunities) {
 const vault=readVault(root),profile=graduationLabel(root),pmap=new Map(plans.map(p=>[p.jobId,p])),opps=new Map(opportunities.map(o=>[o.url,o]));
 const factsKey=digest([readFileSync(join(root,'cv.md'),'utf8'),readFileSync(join(root,'config/profile.yml'),'utf8'),vault.answers.map(a=>[a.id,a.revision,a.status])]);
 const states=yaml.load(readFileSync(new URL('../../templates/states.yml',import.meta.url),'utf8')).states;
 const timelines=foldObservations(parseStatusLog(existsSync(join(root,'data/status-log.tsv'))?readFileSync(join(root,'data/status-log.tsv'),'utf8'):'',states).observations);
 const receipts=existsSync(join(root,'local/app/submission-receipts.json'))?JSON.parse(readFileSync(join(root,'local/app/submission-receipts.json'),'utf8')):[];
 const entries=jobs.map(j=>{const docs=documents.filter(d=>d.jobId===j.id);const outdatedDocuments=[];
 for(const d of docs){try{let text=docCache.get(d.docxHash);if(text===undefined){text=execFileSync('/usr/bin/unzip',['-p',d.docx,'word/document.xml'],{encoding:'utf8',maxBuffer:4000000}).replace(/<[^>]+>/g,'');docCache.set(d.docxHash,text);}if(profile!=='May 2027'&&/Expected\s*May\s*2027/i.test(text))outdatedDocuments.push(`${d.kind==='resume'?'Résumé':'Cover letter'} v${d.revision} still states May 2027; confirmed graduation is ${profile}.`);}catch{outdatedDocuments.push('Document text could not be checked against the verified profile.');}}
 let old=false;try{if(j.report?.path)old=/expected(?: graduation is)?\s+May\s+2027/i.test(readFileSync(j.report.path.startsWith('/')?j.report.path:join(root,j.report.path),'utf8').split('## Job Description')[0])&&profile!=='May 2027';}catch{}
 const entry=readiness(j,{plan:pmap.get(j.id),documents:docs,review:vault.applications[j.id],profile,description:opps.get(j.url)?.description||'',outdatedDocuments,outdatedEvaluation:old,factsKey});
 const followupDue=vault.followups[j.id]?.due||null;const today=new Intl.DateTimeFormat('en-CA',{timeZone:'America/New_York'}).format(new Date());const followupReminderDue=!!j.followupDue||!!(followupDue&&followupDue<=today);
 return {...entry,boardPreparing:vault.applications[j.id]?.boardPreparing===true,notes:vault.applications[j.id]?.notes||'',history:(timelines.get(String(j.trackerNum))||timelines.get(j.trackerNum)||[]).map(t=>({at:t.date||'Date unavailable',text:t.from+' → '+t.to})),confirmations:receipts.filter(r=>r.jobId===j.id).map(r=>({at:r.submittedAt||'Date unavailable',text:'Manual submission · '+r.status+' · '+(r.files||[]).map(f=>(f.name||f.label)+' ('+f.format+')').join(', ')})),priority:entry.priority+(followupReminderDue?12000:0),labels:followupReminderDue?[...entry.labels,'Follow-up due']:entry.labels,followupReminderDue,answerCount:vault.answers.filter(a=>a.status==='confirmed'&&a.scope==='application'&&a.context===identityKey(j)).length,practiceCount:(vault.practice[j.id]||[]).length,followupDue};
 }).sort((a,b)=>b.priority-a.priority);
 return {profile,entries,library:listAnswers(root).map(({value,history,...metadata})=>metadata),skills:skillsIntelligence(jobs,opportunities,readFileSync(join(root,'cv.md'),'utf8')),calendar:entries.filter(e=>{const j=jobs.find(j=>j.id===e.jobId);return ['Internship','Graduate program'].includes(j?.category)&&!j.archived&&!j.expired&&!e.submitted&&(j.workplaceAssessment?!j.workplaceAssessment.blocked:!['not-remote','excluded'].includes(j.remote?.verdict));}).sort((a,b)=>(a.deadline||'9999').localeCompare(b.deadline||'9999')),notes:'Readiness is a review checklist, not employer acceptance. Ambiguous opportunities remain available. Final submission always occurs on the employer website.'};
}
export function withCenterLock(root,fn) {
 const dir=join(root,'local/private-lock');mkdirSync(join(root,'local'),{recursive:true});
 if(existsSync(dir)){let live=false;try{process.kill(Number(readFileSync(join(dir,'pid'),'utf8')),0);live=true;}catch{if(Date.now()-statSync(dir).mtimeMs<30000)live=true;}if(live)throw Error('Another private update is in progress. Try again.');rmSync(dir,{recursive:true});}
 mkdirSync(dir);writeFileSync(join(dir,'pid'),String(process.pid));try{return fn();}finally{rmSync(dir,{recursive:true,force:true});}
}
export function saveApplicationReview(root,job,entry,input) {
 if(input.key!==entry.key)throw Error('Application or documents changed. Reopen the review before saving.');
 const v=readVault(root);const old=v.applications[job.id]||{};
 for(const field of ['remoteEvidence','academicEvidence','notes'])if(input[field]!==undefined&&(typeof input[field]!=='string'||input[field].length>4000))throw Error('Evidence must be text within 4000 characters.');
 if(input.deferredUntil!==undefined&&input.deferredUntil!==null&&dayValue(input.deferredUntil)!==input.deferredUntil)throw Error('Choose a valid defer date.');
 v.applications[job.id]={...old,notes:input.notes?.trim()??old.notes??'',reviewKey:entry.key,screeningReviewed:input.screeningReviewed===true,qualificationsReviewed:input.qualificationsReviewed===true,supportingReviewed:input.supportingReviewed===true,finalReviewed:input.finalReviewed===true,remoteEvidence:input.remoteEvidence?.trim()||'',academicEvidence:input.academicEvidence?.trim()||'',deferredUntil:input.deferredUntil??old.deferredUntil,skipped:input.skipped??old.skipped,updatedAt:new Date().toISOString()};writeVault(root,v);if(input.skipped===true)recordDecision(root,job,'skipped');else if(input.deferredUntil)recordDecision(root,job,'deferred');
}
export function interviewPackage(root,job,opportunity) {
 const cv=readFileSync(join(root,'cv.md'),'utf8'),jd=opportunity?.description||'';
 const skills=skillsIntelligence([job],opportunity?[opportunity]:[],cv).rows;
 const questions=[{category:'Behavioral',question:'Tell me about a time you clarified an ambiguous analytical problem.'},{category:'Behavioral',question:'How did you explain a technical result to a nontechnical audience?'},{category:'Portfolio',question:'Choose a project from your verified CV. Explain the data, your contribution, validation and limitations.'},{category:'SQL',question:'How would you find the most recent record per customer, handle ties, and validate a join for duplicate inflation?'},{category:'Python',question:'How would you build a reproducible data-cleaning pipeline and test missing-value handling?'},{category:'R',question:'How would you group and summarize a dataset in R and inspect model assumptions?'},{category:'Statistics',question:'Explain a confidence interval, confounding, and how you would design a valid comparison.'},{category:'Machine learning',question:'How would you prevent leakage, select a baseline and evaluate a model under class imbalance?'},...skills.filter(s=>['Method','Platform'].includes(s.category)).slice(0,4).map(s=>({category:'Position technical',question:`The posting mentions ${s.label}. Describe a relevant workflow and the evidence you would use to validate its results.`})),{category:'Ask interviewer',question:'What would success in the first 90 days look like, and how are analytical results reviewed?'},{category:'Ask interviewer',question:'Which data-quality and collaboration challenges would this position help address?'}];
 const evidence=cv.split('\n').filter(l=>l.trim()&&!l.startsWith('#')).slice(0,90);
 const projectText=cv.split('## Projects\n')[1]?.split('\n## ')[0]||'';
 const starDrafts=projectText.split(/^### /m).slice(1).map(block=>{const lines=block.split('\n'),title=lines[0],bullets=lines.filter(l=>l.startsWith('- ')).map(l=>l.slice(2));return {title,source:'cv.md — Projects',situation:`For my portfolio project, ${title}.`,task:'[Add the actual objective and your responsibility; the CV does not fully describe the project context.]',action:bullets.join(' '),result:bullets.at(-1)||'[Add only an outcome you can substantiate.]'};});
 return {starDrafts,jobId:job.id,source:job.url||'',employerSummary:jd?jd.split(/\n|(?<=[.!?])\s+/).map(s=>s.trim()).filter(s=>s&&!/^(?:#|\*\*(?:Company|Location|Employment|URL|Source)|https?:)/i.test(s)).slice(0,4).join(' ').replace(/\*\*/g,'').slice(0,1300):'No captured employer description. Open the original posting for research; no independent employer research has been asserted.',questions,evidence,star:'Situation: identify a real project or role from the evidence. Task: state your actual responsibility. Action: describe only what you personally did. Result: use a CV-backed result or describe the outcome qualitatively; leave unknown metrics blank.',practice:readVault(root).practice[job.id]||[],followup:readVault(root).followups[job.id]||{due:'',draft:''}};
}
export function savePractice(root,job,input) {
 if(typeof input.question!=='string'||!input.question||typeof input.answer!=='string'||input.answer.length>20000)throw Error('Choose a question and enter a practice answer.');
 const v=readVault(root);v.practice[job.id]=[...(v.practice[job.id]||[]),{question:input.question,answer:input.answer,at:new Date().toISOString(),feedback:'Self-review: identify the situation and your responsibility; distinguish your actions from team work; substantiate results; explain limitations. This rubric does not score hiring prospects.'}];writeVault(root,v);
}
export function saveFollowup(root,job,input) {if(typeof input.draft!=='string'||input.draft.length>20000||input.due&&dayValue(input.due)!==input.due)throw Error('Enter a valid follow-up date and draft.');const v=readVault(root);v.followups[job.id]={due:input.due||'',draft:input.draft,updatedAt:new Date().toISOString()};writeVault(root,v);}
export function calendarICS(jobs,entries) {
 const esc=s=>String(s||'').replace(/\\/g,'\\\\').replace(/\n/g,'\\n').replace(/,/g,'\\,').replace(/;/g,'\\;');
 return ['BEGIN:VCALENDAR','VERSION:2.0','PRODID:-//ApplySpace//Internship deadlines//EN',...entries.filter(e=>e.deadline&&!e.submitted).flatMap(e=>{const j=jobs.find(j=>j.id===e.jobId);return ['BEGIN:VEVENT',`UID:${e.jobId}-deadline@careerops.local`,'DTSTAMP:'+new Date().toISOString().replace(/[-:]/g,'').replace(/\.\d{3}/,''),'DTSTART;VALUE=DATE:'+e.deadline.replaceAll('-',''),'SUMMARY:'+esc('Apply: '+j.company+' — '+j.title),'DESCRIPTION:'+esc('Advertised deadline. Verify employer timezone and closing time.\n'+j.url),'END:VEVENT'];}),'END:VCALENDAR',''].join('\r\n');
}

export function recordWithdrawal(root,job,input){
 if(input?.confirmed!==true||typeof input.withdrawn!=='boolean')throw Error('Explicit local withdrawal confirmation required.');
 const vault=readVault(root),old=vault.applications[job.id]||{};
 vault.applications[job.id]={...old,withdrawn:input.withdrawn,withdrawnAt:input.withdrawn?new Date().toISOString():null,updatedAt:new Date().toISOString()};writeVault(root,vault);
}
