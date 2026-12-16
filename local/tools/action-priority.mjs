/** Display-only action urgency. Never changes eligibility, approval, workflow or qualification. */
export const PRIORITY_LEVELS=[{level:'critical',label:'Critical',rank:5,color:'#F4717F'},{level:'high',label:'High',rank:4,color:'#F5AA68'},{level:'medium',label:'Medium',rank:3,color:'#E8CB6B'},{level:'normal',label:'Normal',rank:2,color:'#77ADFF'},{level:'low',label:'Backlog',rank:1,color:'#929CAC'}];
const postedStates=new Set(['Applied','Responded','Assessment','Interview','Offer','Hired','Rejected']);
const day=d=>new Intl.DateTimeFormat('en-CA',{timeZone:'America/New_York'}).format(d);
export function actionPriority(job,entry={},documents=[],now=new Date()) {
 const blockers=entry.blockers||[],docs=documents.filter(d=>d.jobId===job.id),facets=[];const today=day(now);const days=Number.isFinite(entry.days)?entry.days:null;
 const submitted=entry.submitted===true||postedStates.has(job.status);const followup=entry.followupReminderDue===true||job.followupDue===true;
 const unavailable=job.archived||job.expired||job.screenReason||['not-remote','excluded'].includes(job.remote?.verdict)||['SKIP','Discarded','Rejected'].includes(job.status);
 const deferred=entry.skipped||entry.deferredUntil&&entry.deferredUntil>today;
 const documentsNeeded=blockers.includes('Documents approval')||docs.some(d=>d.status!=='approved'||d.needsRefresh);
 const screeningNeeded=blockers.includes('Screening answers required');
 if(documentsNeeded&&!submitted)facets.push('documents');if(screeningNeeded&&!submitted)facets.push('screening');if(days!==null&&days>=0&&days<=7)facets.push('deadline');if(['Internship','Graduate program'].includes(job.category))facets.push('internship');if(followup)facets.push('followup');if(entry.ready)facets.push('ready');if(blockers.includes('Evaluation pending')||job.score==null)facets.push('evaluation');if(blockers.some(b=>/Remote|Graduation|eligibility/i.test(b)))facets.push('eligibility');
 let level='normal',reason='New opportunity awaiting your review.',nextAction='Review opportunity';
 if(unavailable){level='low';reason=job.expired?'Posting has expired.':job.archived?'Archived by you.':job.screenReason||'Employment requirements or recorded status exclude this opportunity.';nextAction='Review record and restriction evidence';}
 else if(deferred){level='low';reason=entry.skipped?'Skipped by you.':'Deferred until '+entry.deferredUntil+'.';nextAction='Revisit saved decision when appropriate';}
 else if(!submitted&&days!==null&&days<0){level='low';reason='The advertised deadline has passed; verify any reopening before proceeding.';nextAction='Verify whether the employer reopened this role';}
 else if(submitted&&!followup){level='low';reason='Already submitted; no follow-up is currently due.';nextAction='View application history';}
 else if(followup){level=entry.followupDue&&entry.followupDue<today?'critical':'high';reason=entry.followupDue?'Follow-up reminder due '+entry.followupDue+'.':'A follow-up is due; its exact date is not available.';nextAction='Review follow-up draft';}
 else if(days!==null&&days>=0&&days<=2){level='critical';reason=days===0?'Advertised deadline is today; verify the employer closing time.':'Advertised deadline is in '+days+' day'+(days===1?'':'s')+'.';}
 else if(days!==null&&days>=3&&days<=7){level='high';reason='Advertised deadline is in '+days+' days.';}
 else if(entry.outdatedDocuments?.length||docs.some(d=>d.needsRefresh)){level='high';reason='Document content or its paired version needs correction before use.';}
 else if(entry.ready){level='high';reason='Review checklist is complete; final application remains your decision.';}
 else if(docs.some(d=>d.status!=='approved')||job.score>=4){level='high';reason=docs.some(d=>d.status!=='approved')?'Prepared documents need your approval.':'Recorded fit warrants attention; eligibility and approval gates still apply.';}
 else if(job.score!=null){level='medium';reason='An evaluated opportunity has review tasks remaining.';}
 if(!unavailable&&!deferred&&!submitted&&!followup&&!(days!==null&&days<0)){
  if(entry.outdatedDocuments?.length||docs.some(d=>d.needsRefresh))nextAction='Correct and review document content';
  else if(blockers.includes('Remote confirmation'))nextAction='Confirm Maryland remote eligibility';
  else if(entry.outdatedEvaluation||job.score==null||blockers.includes('Evaluation pending'))nextAction='Review qualification evaluation';
  else if(blockers.includes('Graduation confirmation'))nextAction='Confirm enrollment and graduation eligibility';
  else if(documentsNeeded)nextAction=docs.length?'Review and approve document drafts':'Prepare document drafts';
  else if(screeningNeeded)nextAction='Review required screening answers';
  else if(entry.ready)nextAction='Review approved application package';
 }
 const p=PRIORITY_LEVELS.find(p=>p.level===level);return {...p,reason,nextAction,facets,deadlineDays:days,qualificationScore:job.score??null,readinessUnchanged:true};
}
export function withActionPriorities(jobs,center,documents,now=new Date()) {const entries=new Map((center?.entries||[]).map(e=>[e.jobId,e]));return jobs.map(j=>({...j,actionPriority:actionPriority(j,entries.get(j.id),documents,now)}));}
