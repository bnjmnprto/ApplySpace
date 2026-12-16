#!/usr/bin/env node
import {refreshControlStatus} from './search-controller.mjs';
import { auditDocument } from './quality-auditor.mjs';
import { recordDecision,saveLearning,saveNetwork } from './advanced-intelligence.mjs';
import { readVault } from './answer-library.mjs';
import { recoveryAction,exportHistory,exportDiagnostics } from './reliability.mjs';
import { withCenterLock,recordWithdrawal,saveApplicationReview,interviewPackage,savePractice,saveFollowup,calendarICS } from './application-center.mjs';
import { prepareBatch } from './batch-preparation.mjs';
import { listAnswers,editAnswer,confirmAnswer } from './answer-library.mjs';
import { validatedUploadPayloads,buildUploadPlan } from '../../lib/approved-materials.mjs';
import { generateDocuments, restoreDocument, refreshEditedDocument, approveDocument, documentSnapshot, beginDocumentEdit, synchronizeEditedDocuments, configureUploadRequirement, exportUploadPackage } from './document-packages.mjs';
import { runContentTask } from './content-tasks.mjs';
import { checkProvider, refreshProviders, PROVIDERS } from './provider-runtime.mjs';
import { writeJSON, startWorkflow, controlWorkflow, configureMode, settings, workflow } from './operation.mjs';
/**
 * app-action.mjs: the ApplySpace app's button handler. Every tracker change
 * goes through career-ops' canonical writers; nothing here submits,
 * sends or spends anything.
 *
 *   approve|unapprove <id>      mark a job "approved to apply" (local mark only; never submits)
 *   archive|unarchive <id>      hide/show a job in the app (local mark only)
 *   dismiss <id>                Discovered → inbox-skip.mjs; Evaluated/SKIP → set-status Discarded --expect-status
 *   search                      start the requested discovery/evaluation workflow
 *   docx <reportNum>            make DOCX twins of the dashboard's CV / cover HTML for that report
 *   usage                       Claude plan usage check (exit 3 = pause evaluations)
 *   evaluate-all                start the guarded manual evaluation queue
 *   pause|resume                cooperatively pause/resume the requested workflow
 * Prints one JSON line {ok, message}. Refreshes local/app/data.json afterwards.
 */
import { readFileSync, writeFileSync, appendFileSync, mkdirSync, renameSync, existsSync, readdirSync, rmSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildAppData } from './app-data.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const STATE = join(ROOT, 'local/app/state.json');
const LOG = join(ROOT, 'local/app/activity.jsonl');
const [cmd, arg, targetStatus, expectedStatus] = process.argv.slice(2);

const out = (ok, message, extra = {}) => { console.log(JSON.stringify({ ok, message, ...extra })); };
const readState = () => { try { return JSON.parse(readFileSync(STATE, 'utf8')); } catch { return { approved: {}, archived: {} }; } };
const writeState = (s) => { mkdirSync(dirname(STATE), { recursive: true }); writeFileSync(STATE + '.tmp', JSON.stringify(s, null, 2)); renameSync(STATE + '.tmp', STATE); };
const log = (text) => { mkdirSync(dirname(LOG), { recursive: true }); appendFileSync(LOG, JSON.stringify({ at: new Date().toISOString(), text }) + '\n'); };
const refresh = () => {
  refreshControlStatus(ROOT);const data = buildAppData();
  const temporary = join(ROOT, `local/app/data.json.${process.pid}.tmp`);
  writeFileSync(temporary, JSON.stringify(data),{mode:0o600});
  renameSync(temporary, join(ROOT, 'local/app/data.json'));
  return data;
};
const node = (args) => execFileSync(process.execPath, args, { cwd: ROOT, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });

function job(id) {
  const j = buildAppData().jobs.find((x) => x.id === id);
  if (!j) { out(false, 'Job not found (it may have changed); refresh and try again.'); process.exit(2); }
  return j;
}

function materialsJob(id) {const d=buildAppData(),j=d.jobs.find(j=>j.id===id),e=d.center.entries.find(e=>e.jobId===id);if(!j)throw Error('Application not found');if(j.workplaceAssessment?j.workplaceAssessment.blocked:j.remoteEligibility?.state==='ineligible')throw Error('Employer evidence conflicts with the configured workplace or geographic requirements. Resolve the posting restriction before preparing materials.');return e?.remoteEvidence?{...j,workplaceAssessment:j.workplaceAssessment?{...j.workplaceAssessment,state:'verified',reasons:[...j.workplaceAssessment.reasons,'Candidate reviewed employer evidence: '+e.remoteEvidence]}:undefined,remote:{verdict:'eligible',text:'Candidate reviewed employer evidence: '+e.remoteEvidence}}:j;}

try {
  if(existsSync(join(ROOT,'local/update.lock'))&&!['stop','cancel','control-status'].includes(cmd))throw Error('Wait for the verified Engine update to finish.');
  if(existsSync(join(ROOT,'local/recovery.lock')))throw Error('A verified restore is running. Wait before changing application data.');
  const demo=existsSync(join(ROOT,'local/workspace.json'))&&JSON.parse(readFileSync(join(ROOT,'local/workspace.json'),'utf8')).demo===true;
  if(demo&&['search','search-internships','search-pathways','evaluate-all','evaluate-selected'].includes(cmd)){
    const {beginCycle}=await import('./search-controller.mjs');
    beginCycle(ROOT,[{name:'Synthetic discovery (offline)',phase:'searching',bin:process.execPath,args:['local/tools/demo-discovery.mjs']},{name:'Refresh saved observations',phase:'refreshing',bin:process.execPath,args:['local/tools/app-data.mjs','--write','--local-only']}]);out(true,'Offline synthetic discovery started. No provider evaluation or network access.');process.exit(0);
  }
  if(demo&&!['demo-reset','launch','refresh','control-status','pause','resume','cancel','stop','answers-read','answer-save','answer-confirm','center-state','center-review','center-withdraw','center-interview','center-practice','center-followup','center-calendar','archive','unarchive','approve','unapprove','document-sync','history-export','diagnostics-export','candidate-decision','learning-save','network-read','network-save'].includes(cmd))throw Error('Demo isolation: external integrations and real application actions are disabled.');
  switch (cmd) {
    case 'demo-reset': {const {initializeWorkspace}=await import('./workspace-initialize.mjs');initializeWorkspace(ROOT,{demo:true,reset:true});refresh();out(true,'Synthetic workspace reset; relaunch Demo to reload correspondence.');break;}
    case 'quality-audit': {const j=job(arg),docs=documentSnapshot().filter(d=>d.jobId===j.id);if(!docs.length)throw Error('Prepare a document before auditing it.');const results=docs.map(d=>auditDocument(ROOT,d,j));refresh();out(true,results.map(r=>r.documentId+': '+r.status).join(' · '));break;}
    case 'candidate-decision': {const j=job(arg);withCenterLock(ROOT,()=>recordDecision(ROOT,j,targetStatus));refresh();out(true,'Candidate preference recorded; application status and mandatory remote rules are unchanged.');break;}
    case 'learning-save': {withCenterLock(ROOT,()=>saveLearning(ROOT,JSON.parse(arg)));refresh();out(true,'Recommendation preferences saved. Mandatory configured workplace requirements remain unchanged.');break;}
    case 'network-read': {console.log(JSON.stringify(readVault(ROOT).network||[]));break;}
    case 'network-save': {withCenterLock(ROOT,()=>saveNetwork(ROOT,JSON.parse(arg)));refresh();out(true,'Private professional contact, referral state and draft saved. Nothing was sent.');break;}
    case 'recovery-backup': {const result=recoveryAction(ROOT,'backup',{folder:arg});out(true,'Backup verified: '+result.files+' files.',{path:result.path});break;}
    case 'recovery-verify': {const result=recoveryAction(ROOT,'verify',{path:arg});out(true,'Verified snapshot '+result.createdAt+' · '+result.fileCount+' files.');break;}
    case 'recovery-restore': {const result=recoveryAction(ROOT,'restore',{path:arg,confirmed:targetStatus==='confirmed'});refresh();out(true,'Restored '+result.restored+' files. Pre-restore backup retained.',{path:result.preRestoreBackup});break;}
    case 'history-export': {out(true,'Application history exported privately.',{path:exportHistory(ROOT,buildAppData().jobs,arg)});break;}
    case 'diagnostics-export': {out(true,'Redacted diagnostics exported; no résumé, answers, contact addresses or credentials included.',{path:exportDiagnostics(ROOT,buildAppData())});break;}
    case 'center-batch': {const r=withCenterLock(ROOT,()=>{const d=buildAppData();return prepareBatch(ROOT,d.jobs,d.center.entries);});refresh();out(true,`${r.jobIds.length} draft packages prepared. Each document requires review and approval.`);break;}
    case 'bulk-enable': {const docs=documentSnapshot();if(docs.filter(d=>d.sample).length<4||docs.filter(d=>d.sample).some(d=>!d.approved))throw Error('Review and approve both sample résumés and cover letters before enabling batch preparation.');writeJSON('local/app/preferences.json',{...settings(),bulkDocumentsPaused:false});refresh();out(true,'Batch drafts enabled. Document approval remains individual.');break;}
    case 'answers-read': { console.log(JSON.stringify(listAnswers(ROOT))); break; }
    case 'center-state': {const d=buildAppData(),matches=d.jobs.filter(j=>targetStatus?Number(j.reportNum)===Number(targetStatus):j.url===arg);if(matches.length!==1)throw Error('No unique application identity.');console.log(JSON.stringify(d.center.entries.find(e=>e.jobId===matches[0].id)));break;}
    case 'answer-save': { withCenterLock(ROOT,()=>editAnswer(ROOT,JSON.parse(arg),targetStatus?job(targetStatus):null));refresh();out(true,'Answer saved as a draft. Review it, then confirm this revision.');break; }
    case 'answer-confirm': {withCenterLock(ROOT,()=>confirmAnswer(ROOT,arg,Number(targetStatus)));refresh();out(true,'Answer confirmed. Sensitive questions still require personal review for each application.');break;}
    case 'center-withdraw': {withCenterLock(ROOT,()=>recordWithdrawal(ROOT,job(arg),JSON.parse(targetStatus)));refresh();out(true,'Local withdrawal state recorded. Nothing was sent to the employer.');break;}
    case 'center-review': {const data=buildAppData(),j=data.jobs.find(j=>j.id===arg),entry=data.center.entries.find(e=>e.jobId===arg);if(!j||!entry)throw Error('Application not found');withCenterLock(ROOT,()=>saveApplicationReview(ROOT,j,entry,JSON.parse(targetStatus)));refresh();out(true,'Application review saved. No form was filled or submitted.');break;}
    case 'center-interview': {const j=job(arg);const opp=JSON.parse(readFileSync(join(ROOT,'local/app/opportunities.json'),'utf8')).find(o=>o.url===j.url);console.log(JSON.stringify(interviewPackage(ROOT,j,opp)));break;}
    case 'center-practice': {withCenterLock(ROOT,()=>savePractice(ROOT,job(arg),JSON.parse(targetStatus)));refresh();out(true,'Practice answer saved privately.');break;}
    case 'center-followup': {withCenterLock(ROOT,()=>saveFollowup(ROOT,job(arg),JSON.parse(targetStatus)));refresh();out(true,'Local follow-up reminder and draft saved. No email was sent.');break;}
    case 'center-calendar': {const d=buildAppData(),path=join(ROOT,'local/app/Internship-deadlines.ics');writeFileSync(path,calendarICS(d.jobs,d.center.calendar));out(true,'Advertised deadlines exported; unknown deadlines were omitted.',{path});break;}
    case 'center-handoff': {const d=buildAppData(),j=d.jobs.find(j=>j.id===arg),e=d.center.entries.find(e=>e.jobId===arg);if(!j||!e||e.key!==targetStatus)throw Error('Application changed. Reopen its review.');const u=new URL(j.url);if(u.protocol!=='https:')throw Error('Valid HTTPS employer URL required');const local=new URL('/apply','http://127.0.0.1:3000');local.searchParams.set('url',j.url);local.searchParams.set('company',j.company);if(j.reportNum)local.searchParams.set('n',j.reportNum);local.searchParams.set('native','review');out(true,e.ready?'Opened assisted preparation. Review every field; submit only on the employer website.':'Opened form inspection. Resolve readiness blockers before filling or attaching documents.',{path:e.ats.assisted?local.href:j.url});break;}
    case 'center-record-submitted': {
      withCenterLock(ROOT,()=>{
      const d=buildAppData(),j=d.jobs.find(j=>j.id===arg),entry=d.center.entries.find(e=>e.jobId===arg),input=JSON.parse(targetStatus);
      if(!j?.trackerNum||j.status!=='Evaluated'||!entry?.ready||input.key!==entry.key||input.confirmed!==true)throw Error('Review the current package and confirm you personally submitted these files before recording submission.');
      const files=validatedUploadPayloads(ROOT,j.id,input.token).map(({buffer,...file})=>file);
      const receipt={jobId:j.id,trackerNum:j.trackerNum,url:j.url,submittedAt:new Date().toISOString(),candidateConfirmed:true,qualificationScore:j.score,qualificationScore100:j.score100,category:j.category,files,status:'pending'};
      const path=join(ROOT,'local/app/submission-receipts.json');const receipts=existsSync(path)?JSON.parse(readFileSync(path,'utf8')):[];if(receipts.some(r=>r.jobId===j.id&&r.status==='recorded'))throw Error('A submission receipt already exists.');
      receipts.push(receipt);writeJSON('local/app/submission-receipts.json',receipts);
      node([join(ROOT,'set-status.mjs'),String(j.trackerNum),'Applied','--expect-status','Evaluated','--note','Candidate confirmed manual employer-site submission and exact approved files in Application Center']);
      receipt.status='recorded';writeJSON('local/app/submission-receipts.json',receipts);});refresh();out(true,'Manual submission recorded with exact approved document versions. Nothing was sent by ApplySpace.');break;
    }
    case 'approve': case 'unapprove': case 'archive': case 'unarchive': {
      const j = job(arg);
      const s = readState();
      const key = cmd.replace(/^un/, '') === 'approve' ? 'approved' : 'archived';
      s[key] ||= {};
      if (cmd.startsWith('un')) delete s[key][j.id]; else s[key][j.id] = new Date().toISOString();
      writeState(s);
      if(cmd==='approve')withCenterLock(ROOT,()=>recordDecision(ROOT,j,'approved'));
      const verb = { approve: 'Approved to apply', unapprove: 'Approval removed', archive: 'Archived', unarchive: 'Restored' }[cmd];
      log(`${verb}: ${j.company} · ${j.title}`);
      refresh();
      out(true, `${verb}: ${j.company}`);
      break;
    }
    case 'status': {
      const j = job(arg);
      const allowed = ['Applied', 'Responded', 'Assessment', 'Interview', 'Offer', 'Hired', 'Rejected', 'Discarded'];
      if (!j.trackerNum || !allowed.includes(targetStatus) || j.status !== expectedStatus) { out(false, 'Status changed or this record is not evaluated. Refresh before recording the outcome.'); break; }
      node([join(ROOT, 'set-status.mjs'), String(j.trackerNum), targetStatus, '--expect-status', expectedStatus, '--note', 'Outcome explicitly recorded by candidate in native app']);
      log(`Outcome recorded: ${j.company} · ${j.title} · ${targetStatus}`); refresh(); out(true, `Recorded ${targetStatus}; no application was sent.`); break;
    }
    case 'dismiss': {
      const j = job(arg);
      if (j.source === 'pipeline') {
        node([join(ROOT, 'inbox-skip.mjs'), '--url', j.url]);
      } else if (['Evaluated', 'SKIP'].includes(j.status)) {
        node([join(ROOT, 'set-status.mjs'), String(j.trackerNum), 'Discarded', '--expect-status', j.status, '--note', 'dismissed in ApplySpace app']);
      } else {
        out(false, `A job in status ${j.status} is not dismissed from the app; archive it instead.`);
        process.exit(2);
      }
      log(`Dismissed: ${j.company} · ${j.title}`);
      refresh();
      out(true, `Dismissed: ${j.company}`);
      break;
    }
    case 'launch': { if (settings().mode === 'on-launch') out(true, startWorkflow('All Opportunities',false,{trigger:'on-launch'})); else out(true, 'On Demand ready'); break; }
    case 'search-pathways': {out(true,startWorkflow('Career Pathways'));break;}
    case 'search': case 'search-internships': {
      out(true, startWorkflow(cmd === 'search-internships' ? 'Internships Only' : 'All Opportunities')); break;
    }
    case 'evaluate-selected': {
      const j = job(arg);
      if (j.score != null) { out(false, 'Already evaluated. Open the report to review.'); break; }
      out(true, startWorkflow('job:' + j.id, true)); break;
    }
    case 'evaluate-all': { out(true, startWorkflow('All Opportunities', true)); break; }
    case 'validate-local': {if(workflow().active)throw Error('Pause the current workflow before validation.');const {validateLocalModel}=await import('./local-model-validation.mjs');const result=await validateLocalModel();refresh();out(true,`${result.correct}/${result.total} local screening fixtures matched. Human review remains required.`);break;}
    case 'providers': { await refreshProviders(); refresh(); out(true,'Provider availability checked without model calls.'); break; }
    case 'provider': {
      if(!PROVIDERS.includes(arg)) throw Error('Unsupported provider');
      const w=workflow(); if(w.active) throw Error('Pause or cancel the active workflow before changing provider. Unfinished work is retained.');
      const p=await checkProvider(arg);
      writeJSON('local/app/preferences.json',{...settings(),provider:arg,...(arg==='ollama'&&p.model?{ollamaModel:p.model}:{})});
      refresh();out(true,`Selected ${arg}. ${p.reason}`);break;
    }
    case 'ollama-model': {
      if(!arg || /cloud|https?:/i.test(arg))throw Error('Choose a local installed model');
      const prev=settings(); writeJSON('local/app/preferences.json',{...prev,ollamaModel:arg});
      const p=await checkProvider('ollama');
      if(!p.available){writeJSON('local/app/preferences.json',prev);throw Error(p.reason);}
      refresh();out(true,'Local model selected: '+arg);break;
    }
    case 'document-mode': {
      if(!['original','conservative','targeted'].includes(arg))throw Error('Unknown document mode');
      writeJSON('local/app/preferences.json',{...settings(),documentCustomization:arg,bulkDocumentsPaused:true});refresh();out(true,'Document customization: '+arg+'; masters are never replaced.');break;
    }
    case 'document-generate': { const docs=generateDocuments(materialsJob(arg),{kind:targetStatus});refresh();out(true,'New draft generated from the original Word master. Review required.');break; }
    case 'document-restore': { const d=documentSnapshot().find(d=>d.id===arg);if(!d)throw Error('Document not found');restoreDocument(arg,job(d.jobId));refresh();out(true,'Original master wording restored in a new draft copy.');break; }
    case 'document-edit': { const path=beginDocumentEdit(arg);refresh();out(true,'Edit the Word copy. Saved content automatically refreshes its PDF; changes require approval.',{path});break; }
    case 'document-sync': { const count=synchronizeEditedDocuments();refresh();out(true,`${count} document pair(s) synchronized.`);break; }
    case 'upload-requirement': { configureUploadRequirement(arg,targetStatus,JSON.parse(expectedStatus));refresh();out(true,'Employer file requirements updated. Review the upload list.');break; }
    case 'upload-export': { const path=exportUploadPackage(arg,targetStatus,expectedStatus);refresh();out(true,'Only the listed approved files were exported. Nothing was uploaded.',{path});break; }
    case 'document-refresh': { refreshEditedDocument(arg);refresh();out(true,'PDF refreshed from edited Word document; approval reset.');break; }
    case 'document-approve': { approveDocument(arg,targetStatus);refresh();out(true,'Document approved for this application version. Nothing was submitted.');break; }
    case 'materials': {
      const j=materialsJob(arg);const result=await runContentTask('materials',j);
      refresh();out(result.status==='done',result.status==='done'?'Résumé and cover letter PDF + DOCX drafts ready for review.':result.message,{paused:result.status==='paused'});break;
    }
    case 'mode': { configureMode(arg); refresh(); out(true, `Operating mode: ${arg}`); break; }
    case 'pause': case 'resume': case 'cancel': case 'stop': { out(true, await controlWorkflow(cmd)); refresh(); break; }
    case 'docx': { throw Error('HTML/Markdown conversion is disabled. Use master-based Prepare and document review in ApplySpace.'); }
    case 'usage': {
      const p=await checkProvider(settings().provider||'claude');refresh();out(p.available,p.reason,{paused:!p.available});break;
    }
    case 'control-status': {out(true,'Saved processing status reloaded.',{control:refreshControlStatus(ROOT)});break;}
    case 'refresh': {
      const d = refresh();
      out(true, `${d.jobs.length} jobs`);
      break;
    }
    default:
      out(false, 'usage: app-action.mjs approve|unapprove|archive|unarchive|dismiss <id> | search | docx <report#> | usage | refresh');
      process.exit(2);
  }
} catch (e) {
  out(false, String(e.stderr || e.message || e).trim().split('\n').slice(-2).join(' '));
  process.exit(1);
}
