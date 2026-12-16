/** Shared, read-only population contract for dashboard, queues and Monitor. */
export const STAGES=['Not started','Preparing','Ready to apply','Submitted','Interviewing','Offer received','Rejected','Withdrawn','Archived'];
export const isInternship=j=>['Internship','Graduate program'].includes(j.category);
export const isSubmitted=j=>['Applied','Responded','Assessment','Interview','Offer','Hired','Rejected'].includes(j.status);
export function isActive(j){return !j.withdrawn&&!j.archived&&!j.expired&&!j.screenReason&&!['SKIP','Discarded','Rejected','Withdrawn'].includes(j.status)&&(j.workplaceAssessment?!j.workplaceAssessment.blocked:remoteClassification(j.remote).state!=='ineligible');}
export function remoteClassification(remote={},url=null,checkedAt=null){
 const ineligible=['not-remote','excluded'].includes(remote.verdict)&&!/^No role-specific|^No remote wording/.test(remote.text||'');
 const state=remote.verdict==='eligible'?'verified':ineligible?'ineligible':['likely','restricted','review'].includes(remote.verdict)?'unverified':'unknown';
 return {state,label:{verified:'Verified remote',unverified:'Remote eligibility unverified',ineligible:'Ineligible',unknown:'Remote eligibility unknown'}[state],evidence:remote.text||'Insufficient employer evidence',source:url,checkedAt};
}
export function applicationStage(j,e={}){
 if(j.archived)return 'Archived';if(j.withdrawn||e.withdrawn||j.status==='Withdrawn')return 'Withdrawn';if(j.status==='Rejected')return 'Rejected';
 if(['Offer','Hired'].includes(j.status))return 'Offer received';if(j.status==='Interview')return 'Interviewing';if(isSubmitted(j))return 'Submitted';
 if(e.ready)return 'Ready to apply';if(e.boardPreparing||j.documentDrafts||e.screeningReviewed||e.remoteEvidence||e.academicEvidence||e.qualificationsReviewed||e.finalReviewed)return 'Preparing';return 'Not started';
}
export function workflowIntelligence(jobs,center,documents=[],now=new Date()){
 const entries=new Map((center?.entries||[]).map(e=>[e.jobId,e]));
 for(const j of jobs){const e=entries.get(j.id)||{};j.withdrawn=e.withdrawn===true;const stage=applicationStage(j,e);const tasks=(e.checklist||[]).filter(c=>['incomplete','blocked'].includes(c.state)).map(c=>({id:c.id,label:c.label,target:c.target,state:c.state}));
 if(e.days!=null&&e.days>=0&&e.days<=7&&!isSubmitted(j))tasks.push({id:'deadline',label:'Deadline in '+e.days+' days',target:'review',state:'incomplete'});
 if(e.followupReminderDue)tasks.push({id:'followup',label:'Follow-up due',target:'followup',state:'incomplete'});
 j.workflow={stage,active:isActive(j),reviewQueue:isActive(j)&&(!e.submitted||e.followupReminderDue)&&!e.skipped&&!e.deferredUntil&&tasks.length>0,tasks,checklist:e.checklist||[]};
 j.remoteEligibility=j.workplaceAssessment?{state:j.workplaceAssessment.state,label:j.workplaceAssessment.label,evidence:j.workplaceAssessment.reasons.join(' '),source:j.url,checkedAt:j.checkedAt}:remoteClassification(j.remote,j.url,j.checkedAt);
 }
 const populations={};const add=(id,label,definition,predicate)=>{const ids=jobs.filter(predicate).map(j=>j.id);populations[id]={id,label,definition,count:ids.length,ids};};
 add('all','All saved opportunities','All retained unique opportunities, including archived and unavailable records.',()=>true);
 add('active','Active opportunities','Not archived, expired, screened out, rejected, withdrawn, discarded or explicitly remote-ineligible.',j=>j.workflow.active);
 add('active-jobs','Active jobs','Active employment opportunities excluding internships and graduate programs.',j=>j.workflow.active&&!isInternship(j));
 add('internships','Active internships','Active internships and graduate programs; unknown academic eligibility remains reviewable.',j=>j.workflow.active&&isInternship(j));
 add('internship-type','Internships','All saved records classified as internships, including screened and expired records.',j=>j.category==='Internship');
 add('graduate-type','Graduate programs','All saved graduate programs, including screened and expired records.',j=>j.category==='Graduate program');
 add('internships-all','Saved student opportunities','All retained internships and graduate programs, including screened and expired records.',isInternship);
 add('evaluated','Evaluated','Non-archived opportunities with a full saved evaluation report and fit score.',j=>!j.archived&&j.score!=null&&!!j.report);
 add('strong','Strong fit','Non-archived full evaluations with fit score at least 4/5; eligibility is separate.',j=>!j.archived&&!!j.report&&j.score>=4);
 add('verified-strong','Verified remote strong fit','Active strong-fit opportunities with verified configured geographic eligibility; other readiness gates still apply.',j=>j.workflow.active&&!!j.report&&j.score>=4&&j.remoteEligibility.state==='verified'&&(!j.workplace||j.workplace.arrangement==='remote'));
 add('review','Review tasks','Active, nondeferred opportunities with unresolved checklist, deadline or follow-up tasks; one row per opportunity.',j=>j.workflow.reviewQueue);
 add('pending','Awaiting evaluation','Active opportunities without a full saved evaluation.',j=>j.workflow.active&&!j.report&&!isSubmitted(j));
 add('documents','Document review','Active opportunities with prepared documents requiring current approval.',j=>j.workflow.active&&j.documentDrafts>0&&!j.documentsApproved&&!isSubmitted(j));
 const reviewDocuments=documents.filter(d=>jobs.some(j=>j.id===d.jobId&&j.workflow.active&&!isSubmitted(j))&&(!d.approved||d.stale));
 populations['document-review-items']={id:'document-review-items',label:'Documents to review',definition:'Current logical résumé or cover letter packages on active unsubmitted opportunities requiring approval; PDF/DOCX pairs count once.',count:reviewDocuments.length,ids:reviewDocuments.map(d=>d.id)};
 add('deadlines-soon','Deadlines in 7 days','Active unsubmitted opportunities with an advertised deadline from today through seven days.',j=>{const days=entries.get(j.id)?.days;return j.workflow.active&&!isSubmitted(j)&&days!=null&&days>=0&&days<=7;});
 add('followups','Follow-ups due','Non-archived opportunities with a due follow-up reminder.',j=>!j.archived&&entries.get(j.id)?.followupReminderDue);
 add('fresh','New in 72 hours','Active opportunities with an original posting date within 72 hours.',j=>j.workflow.active&&j.fresh);
 add('screened','Screened out','Saved opportunities with a deterministic screening reason.',j=>!!j.screenReason);
 add('expired','Expired','Saved opportunities with an expired posting or dated deadline.',j=>!!j.expired);
 for(const s of STAGES)add('stage:'+s,s,'Current application lifecycle stage; mutually exclusive, including archived records.',j=>j.workflow.stage===s);
 const pipeline=[['Discovered','pipeline:Discovered',j=>j.workflow.active&&j.workflow.stage==='Not started'&&!j.report],['Evaluated','pipeline:Evaluated',j=>j.workflow.active&&j.workflow.stage==='Not started'&&!!j.report],...['Preparing','Ready to apply','Submitted','Interviewing','Offer received'].map(s=>[s,'pipeline:'+s,j=>!j.archived&&j.workflow.stage===s&&(!['Preparing','Ready to apply'].includes(s)||j.workflow.active)])];
 for(const [label,id,predicate] of pipeline)add(id,label==='Offer received'?'Offers':label==='Ready to apply'?'Ready to Apply':label,'Current mutually exclusive stage, excluding unavailable pre-application opportunities and archived records.',predicate);
 add('submitted-history','Ever submitted','Non-archived records currently in submitted, response, assessment, interview, offer, hired or rejected status.',j=>!j.archived&&isSubmitted(j));
 return {populations,pipeline:pipeline.map(([,id])=>populations[id]),stages:STAGES.map(s=>populations['stage:'+s]),definitionsVersion:1};
}
