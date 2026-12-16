import {readFileSync,existsSync,realpathSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';import {execFileSync} from 'node:child_process';import {getCareerOpsRoot} from '../../path-resolver.mjs';
import {buildAppData} from './app-data.mjs';import {withCenterLock} from './application-center.mjs';import {readVault} from './answer-library.mjs';
import {resumeAnalysis} from './resume-intelligence.mjs';
import {interviewPlan,saveInterviewPlan,publicPosting,previewImport,commitImport,planBoardMove,saveBoardLocal,recommendations,employerProfiles,calendarEvents,saveCalendarEvent,saveSkillProgress,masterLibrary,addMaster,assignMaster,readJSON,atomicJSON} from './premium-features.mjs';
const root=getCareerOpsRoot(),[command,path]=process.argv.slice(2);
try {
 let input={};if(path){if(path==='--stdin')input=JSON.parse(readFileSync(0,'utf8'));else{const p=realpathSync(path);if(!p.startsWith(realpathSync(join(root,'local/app/requests'))+'/'))throw Error('Private request file required');const raw=readFileSync(p,'utf8');if(raw.length>2500000)throw Error('Request exceeds size limit');input=JSON.parse(raw);}}
 const data=command==='read'&&existsSync(join(root,'local/app/data.json'))?readJSON(root,'local/app/data.json',null):buildAppData(),jobs=data.jobs;let result={ok:true,message:'Saved locally; nothing was submitted.'};
 if(command==='read')result={groups:recommendations(jobs),employers:employerProfiles(jobs,readJSON(root,'local/app/opportunities.json',[])),events:calendarEvents(root,jobs),masters:masterLibrary(root).items,progress:Object.values(readVault(root).skillProgress||{})};
 else if(command==='resume-analysis')result=resumeAnalysis(root,input,jobs);
 else if(command==='interview-plan'){const j=jobs.find(j=>j.id===input.jobId);if(!j)throw Error('Choose an opportunity');result=interviewPlan(root,j);}
 else if(command==='interview-plan-save')withCenterLock(root,()=>saveInterviewPlan(root,input,jobs));
 else if(command==='import-fetch'){if(process.env.APPLYSPACE_DEMO==='1')throw Error('Demo has no external access. Use a pasted synthetic description.');result=await publicPosting(input.url);}
 else if(command==='import-preview')result={rows:previewImport(input,jobs)};
 else if(command==='import-save')result.message=withCenterLock(root,()=>commitImport(root,input,jobs))+' reviewed opportunities saved. Employer legitimacy and liveness remain unconfirmed.';
 else if(command==='board-move'){withCenterLock(root,()=>{const j=jobs.find(j=>j.id===input.jobId);if(!j)throw Error('Opportunity no longer exists');const plan=planBoardMove(j,data.center.entries.find(e=>e.jobId===j.id),input.target,input);if(plan.kind==='outcome'){execFileSync(process.execPath,[join(root,'set-status.mjs'),String(j.trackerNum),plan.status,'--expect-status',j.status,'--note','Confirmed actual outcome recorded by candidate on ApplySpace Board'],{cwd:root,stdio:'pipe'});}else if(plan.kind==='archived'){const p='local/app/state.json',state=readJSON(root,p,{approved:{},archived:{}});state.archived||={};state.archived[j.id]=new Date().toISOString();atomicJSON(root,p,state);}else saveBoardLocal(root,j,plan);});}
 else if(command==='calendar-save')withCenterLock(root,()=>saveCalendarEvent(root,input,jobs));
 else if(command==='skill-save')withCenterLock(root,()=>saveSkillProgress(root,input));
 else if(command==='master-add')withCenterLock(root,()=>addMaster(root,input));
 else if(command==='master-assign')withCenterLock(root,()=>assignMaster(root,input,jobs));
 else throw Error('Unsupported workspace operation');
 console.log(JSON.stringify(result));
}catch(e){console.log(JSON.stringify({ok:false,message:e.message}));process.exitCode=2;}
