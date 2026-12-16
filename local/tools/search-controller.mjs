/** ApplySpace's one persistent search cycle. Owns process identities, not process-name guesses. */
import {readFileSync,writeFileSync,renameSync,mkdirSync,existsSync,rmSync,openSync,closeSync,readdirSync,statSync} from 'node:fs';
import {spawn,execFileSync} from 'node:child_process';
import {join,dirname,resolve} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {randomUUID,createHash} from 'node:crypto';
const SELF=fileURLToPath(import.meta.url), sleep=ms=>new Promise(r=>setTimeout(r,ms));
const stamp=()=>new Date().toISOString();
export const readAt=(root,name,fallback={})=>{try{return JSON.parse(readFileSync(join(root,name),'utf8'));}catch{return fallback;}};
export function writeAt(root,name,value){const p=join(root,name);mkdirSync(dirname(p),{recursive:true});const tmp=p+'.'+process.pid+'.tmp';writeFileSync(tmp,JSON.stringify(value,null,2),{mode:0o600});renameSync(tmp,p);}
export function processTable(){
  const text=execFileSync('/bin/ps',['-axo','pid=,ppid=,pgid=,lstart=,stat=,command='],{encoding:'utf8',maxBuffer:12*1024*1024});
  return text.split('\n').flatMap(line=>{const m=line.match(/^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\w+\s+\w+\s+\d+\s+[\d:]+\s+\d+)\s+(\S+)\s+(.+)$/);return m?[{pid:+m[1],ppid:+m[2],pgid:+m[3],birth:m[4].replace(/\s+/g,' '),stat:m[5],command:m[6],identity:createHash('sha256').update(m[4].replace(/\s+/g,' ')+'\0'+m[6]).digest('hex')}]:[];});
}
function startedProcess(pid){for(let n=0;n<100;n++){const p=processTable().find(p=>p.pid===pid);if(p&&p.command.includes(SELF))return p;Atomics.wait(new Int32Array(new SharedArrayBuffer(4)),0,0,10);}throw Error('Search worker did not initialize.');}
const live=p=>p && !/^Z/.test(p.stat);
const same=(a,b)=>live(a)&&a.pid===b?.pid&&(a.identity===b.identity||(b.spawnRegistered&&a.birth===b.birth&&a.pgid===b.pgid));
const record=p=>p&&({pid:p.pid,ppid:p.ppid,pgid:p.pgid,birth:p.birth,stat:p.stat,identity:p.identity,...(p.spawnRegistered?{spawnRegistered:true}:{})});
export function withControlLock(root,fn){
 const lock=join(root,'local/app/search-control.lock');mkdirSync(dirname(lock),{recursive:true});const me=processTable().find(p=>p.pid===process.pid);
 for(let attempt=0;attempt<200;attempt++){
  try{mkdirSync(lock);}catch(e){if(e.code!=='EEXIST')throw e;const owner=readAt(root,'local/app/search-control.lock/owner.json');const p=processTable().find(p=>p.pid===owner.pid);if((owner.pid&&!same(p,owner))||(!owner.pid&&(()=>{try{return Date.now()-statSync(lock).mtimeMs>1000}catch{return true}})())){try{rmSync(lock,{recursive:true});}catch{}}else Atomics.wait(new Int32Array(new SharedArrayBuffer(4)),0,0,10);continue;}
  try{writeAt(root,'local/app/search-control.lock/owner.json',me);return fn();}finally{rmSync(lock,{recursive:true,force:true});}
 }
 throw Error('Search control is busy; retry.');
}
export function ownedProcesses(root,w=readAt(root,'local/app/workflow.json'),table=processTable()){
 const ledger=w.runId?(()=>{try{return readFileSync(join(root,'local/app/cycles',w.runId,'worker-ledger.jsonl'),'utf8').trim().split('\n').flatMap(l=>{try{return [JSON.parse(l)]}catch{return []}})}catch{return []}})():[];
 const known=new Map([...(w.owned||[]),...ledger].map(p=>[p.pid,p]));const ids=new Set(table.filter(p=>same(p,known.get(p.pid))).map(p=>p.pid));
 if(same(table.find(p=>p.pid===w.controller?.pid),w.controller))ids.add(w.controller.pid);
 // A legacy PID is trusted only if it still runs the exact application worker in this root.
 if(!w.runId&&w.pid){const p=table.find(p=>p.pid===w.pid);if(live(p)&&p.command.includes(join(root,'local/tools/operation.mjs'))&&p.command.includes('--run'))ids.add(p.pid);}
 let changed=true;while(changed){changed=false;for(const p of table)if(live(p)&&ids.has(p.ppid)&&!ids.has(p.pid)){ids.add(p.pid);changed=true;}}
 // Keep orphaned descendants in a registered worker group, including detached browser/CLI groups.
 const groups=new Set(table.filter(p=>ids.has(p.pid)&&p.pid===p.pgid).map(p=>p.pgid));
 for(const p of table)if(live(p)&&groups.has(p.pgid))ids.add(p.pid);
 return table.filter(p=>live(p)&&ids.has(p.pid)&&p.command!=='(ps)'&&!/^\/?(?:bin\/)?ps -axo pid=,ppid=,pgid=,lstart=,stat=,command=/.test(p.command)).map(p=>({...p,...(known.get(p.pid)?.spawnRegistered?{spawnRegistered:true}:{})}));
}
function update(root,runId,fn){return withControlLock(root,()=>{const w=readAt(root,'local/app/workflow.json');if(w.runId!==runId)return w;const result=fn(w)||w;writeAt(root,'local/app/workflow.json',result);writeStatus(root,result);return result;});}
const unfinished=w=>Boolean(w.plan?.some(s=>!(w.completed||[]).includes(s.name)));
export function controlSnapshot(root,w=readAt(root,'local/app/workflow.json'),table=processTable()){
 let state=w.state||'idle'; const workers=ownedProcesses(root,w,table).filter(p=>!(['completed','stopped','failed'].includes(state)&&p.pid===w.controller?.pid)),active=workers.length>0;
 if(['running','starting'].includes(state)&&!active)state='interrupted';
 if(state==='paused'&&!active)state='paused';
 const label=state==='stopping'?'Stopping':state==='paused'||state==='interrupted'?'Paused':state==='failed'?'Error':state==='completed'?'Completed':state==='running'||state==='starting'?(w.phase==='evaluating'?'Evaluating':'Searching'):'Idle';
 const blocked=state==='stopping';return {runId:w.runId||null,state,status:label,step:label==='Idle'?'No search running':label==='Completed'?'One search cycle completed':w.step||null,detail:w.error||w.reason||(state==='interrupted'?'Interrupted work is saved. Resume explicitly.':state==='stopped'?'Stopped. Completed results and unfinished checkpoints are saved.':null),active,workerCount:workers.length,canRun:!active&&!blocked,canPause:active&&['running','starting'].includes(state),canResume:!blocked&&['paused','interrupted','stopped','failed'].includes(state)&&unfinished(w),canStop:active||['running','starting','paused','stopping','interrupted','failed'].includes(state),mode:readAt(root,'local/app/preferences.json').mode||'on-demand',updatedAt:stamp()};
}
function writeStatus(root,w){const s=controlSnapshot(root,w);writeAt(root,'local/app/search-status.json',s);return s;}
export function refreshControlStatus(root){return withControlLock(root,()=>writeStatus(root,readAt(root,'local/app/workflow.json')));}
function signalProcesses(list,signal){
 const table=processTable();for(const p of [...list].reverse())if(same(table.find(q=>q.pid===p.pid),p)){try{process.kill(p.pid,signal);}catch(e){if(e.code!=='ESRCH')throw e;}}
}
async function terminateOwned(root,runId,{includeController=true,grace=1400}={}){
 let w=readAt(root,'local/app/workflow.json');if(w.runId!==runId)return [];
 const select=()=>{const current=readAt(root,'local/app/workflow.json');return current.runId===runId?ownedProcesses(root,current).filter(p=>includeController||p.pid!==current.controller?.pid):[];};
 let targets=select();signalProcesses(targets,'SIGTERM');signalProcesses(targets,'SIGCONT');const until=Date.now()+grace;
 while(Date.now()<until&&select().length){await sleep(80);const next=select();for(const p of next)if(!targets.some(t=>same(p,t))){signalProcesses([p],'SIGTERM');targets.push(p);}}
 targets=select();if(targets.length)signalProcesses(targets,'SIGKILL');
 const finalUntil=Date.now()+4000;while(Date.now()<finalUntil&&select().length){signalProcesses(select(),'SIGKILL');await sleep(80);}
 return select();
}
function markTasksInterrupted(root,runId){return withControlLock(root,()=>{
 if(readAt(root,"local/app/workflow.json").runId!==runId || readAt(root,"local/app/workflow.json").state!=="stopped")return;
 const taskDir=join(root,'local/app/tasks');const table=processTable();if(existsSync(taskDir))for(const name of readdirSync(taskDir).filter(n=>n.endsWith('.json'))){const path='local/app/tasks/'+name,t=readAt(root,path);if(t.status==='running'&&!table.some(p=>p.pid===t.pid&&live(p))){t.status='interrupted';t.error='Stopped by you. Completed stages and partial output are saved.';writeAt(root,path,t);}}
 // Completed model stages/raw output are retained; no approval/document file is touched.
 const auto=readAt(root,'local/app/automation.json');if(auto.queue){auto.queue.running=false;auto.queue.finishedAt=stamp();auto.queue.pausedReason='Stopped by you. Resume explicitly to continue unfinished work.';auto.current=null;writeAt(root,'local/app/automation.json',auto);}
 for(const name of ['.daily.lock','.eval.lock']){const p=join(root,'local/logs',name);if(existsSync(p))rmSync(p,{recursive:true,force:true});}
 });}
export async function stopCycle(root){
 let runId;withControlLock(root,()=>{const w=readAt(root,'local/app/workflow.json');runId=w.runId;w.state='stopping';w.reason='Stopping owned workers and in-flight requests…';w.stopRequestedAt=stamp();w.automaticBlocked=true;writeAt(root,'local/app/workflow.json',w);writeFileSync(join(root,'local/app/workflow.cancel'),'stop');writeFileSync(join(root,'local/app/automation.pause'),'stop');writeStatus(root,w);});
 const remaining=await terminateOwned(root,runId);
 // A quiet confirmation catches late child exits; never show Idle while an owned worker is live.
 await sleep(150);const late=ownedProcesses(root,readAt(root,'local/app/workflow.json'));
 const rest=late.length?await terminateOwned(root,runId,{grace:100}):remaining;
 const w=update(root,runId,w=>{w.state=rest.length?'failed':'stopped';w.reason=rest.length?'Unable to stop every owned worker. Stop again.':'Stopped by you. Checkpoints preserved; automatic restart is blocked.';w.error=rest.length?'Workers remain: '+rest.map(p=>p.pid).join(', '):null;w.stoppedAt=stamp();w.owned=rest;if(!rest.length){delete w.pid;delete w.controller;delete w.stageWorker;}return w;});
 if(!rest.length)markTasksInterrupted(root,runId);return refreshControlStatus(root);
}
export async function pauseCycle(root){
 const w=withControlLock(root,()=>{const w=readAt(root,'local/app/workflow.json');const s=controlSnapshot(root,w);if(!s.canPause)throw Error('There is no active search to pause.');w.state='paused';w.reason=w.phase==='evaluating'?'Paused. Completed stages are saved; interrupted model generation restarts on Resume.':'Search suspended at its current position.';writeFileSync(join(root,'local/app/workflow.pause'),'pause');writeFileSync(join(root,'local/app/automation.pause'),'pause');w.owned=ownedProcesses(root,w).map(record);writeAt(root,'local/app/workflow.json',w);if(w.phase!=='evaluating')signalProcesses(ownedProcesses(root,w).filter(p=>p.pid!==w.controller?.pid),'SIGSTOP');writeStatus(root,w);return w;});
 if(w.phase==='evaluating'){
  // An already submitted remote inference cannot be frozen. Disconnect it instead of leaving it spending.
  const remaining=await terminateOwned(root,w.runId,{includeController:false});const until=Date.now()+1200;while(readAt(root,'local/app/workflow.json').stageWorker && Date.now()<until)await sleep(40);if(remaining.length)throw Error('Some evaluation workers could not be paused. Use Stop Search.');
 }else{
  let targets=ownedProcesses(root,w).filter(p=>p.pid!==w.controller?.pid);signalProcesses(targets,'SIGSTOP');await sleep(60);targets=ownedProcesses(root,readAt(root,'local/app/workflow.json')).filter(p=>p.pid!==w.controller?.pid);signalProcesses(targets,'SIGSTOP');
 }
 return refreshControlStatus(root);
}
function launchController(root,w){
 mkdirSync(join(root,'local/logs'),{recursive:true});const fd=openSync(join(root,'local/logs/workflow.log'),'a');
 const child=spawn(process.execPath,[SELF,'--cycle',root,w.runId],{cwd:root,detached:true,stdio:['ignore',fd,fd],env:{...process.env,CAREER_OPS_ROOT:root,APPLYSPACE_RUN_ID:w.runId}});closeSync(fd);child.unref();
 const p=startedProcess(child.pid);w.pid=p.pid;w.controller=record(p);w.owned=[record(p)];writeAt(root,'local/app/workflow.json',w);writeStatus(root,w);return w;
}
export function beginCycle(root,plan,{category='All Opportunities',trigger='manual',evaluationOnly=false}={}){
 return withControlLock(root,()=>{
  if(existsSync(join(root,'local/update.lock')))throw Error('Wait for the local Engine update to finish.');
  if(existsSync(join(root,'local/recovery.lock')))throw Error('Wait for the verified restore to finish.');
  const old=readAt(root,'local/app/workflow.json');if(trigger!=='manual'&&(old.automaticBlocked||['paused','stopped','stopping','failed','interrupted'].includes(old.state)||ownedProcesses(root,old).length))return null;if(ownedProcesses(root,old).length||old.state==='stopping')throw Error('A search is already active. Pause, resume or stop it first.');
  const mode=readAt(root,'local/app/preferences.json').mode||'on-demand';
  if(trigger!=='manual'&&(old.automaticBlocked||!((trigger==='scheduled'&&mode==='scheduled')||(trigger==='on-launch'&&mode==='on-launch'))))return null;
  if(trigger!=='manual'&&['paused','interrupted','stopped','failed'].includes(old.state))return null;
  const w={version:2,runId:randomUUID(),state:'starting',phase:plan[0]?.phase||'searching',category,trigger,evaluationOnly,startedAt:stamp(),completed:[],plan,owned:[],automaticBlocked:false,step:'Starting one search cycle'};
  for(const name of ['workflow.cancel','workflow.pause','automation.pause'])rmSync(join(root,'local/app',name),{force:true});return launchController(root,w);
 });
}
export async function resumeCycle(root){
 const previous=readAt(root,'local/app/workflow.json');
 if(!same(processTable().find(p=>p.pid===previous.controller?.pid),previous.controller)&&ownedProcesses(root,previous).length)await stopCycle(root);
 return withControlLock(root,()=>{let w=readAt(root,'local/app/workflow.json');const status=controlSnapshot(root,w);if(!status.canResume)throw Error('There is no unfinished search to resume.');
  w.state='running';w.reason='Continuing saved work';w.error=null;w.automaticBlocked=false;for(const name of ['workflow.cancel','workflow.pause','automation.pause'])rmSync(join(root,'local/app',name),{force:true});
  if(same(processTable().find(p=>p.pid===w.controller?.pid),w.controller)){writeAt(root,'local/app/workflow.json',w);signalProcesses(ownedProcesses(root,w).filter(p=>p.pid!==w.controller.pid),'SIGCONT');writeStatus(root,w);return w;}
  w.state='starting';w.owned=[];delete w.stageWorker;return launchController(root,w);
 });
}
export function assertCycleAllowed(root){const runId=process.env.APPLYSPACE_RUN_ID;if(!runId)return;const w=readAt(root,'local/app/workflow.json');if(w.runId!==runId||!['running','starting'].includes(w.state)){const e=Error(w.state==='paused'?'Paused by you. Unfinished output saved.':'Search stopped. No further work is authorized.');e.paused=true;e.controlled=true;throw e;}}
async function cycle(root,id){
 for(let n=0;n<100;n++){const w=readAt(root,'local/app/workflow.json');if(w.runId===id&&w.controller?.pid===process.pid)break;await sleep(20);}
 let quit=false;process.on('SIGTERM',()=>{quit=true;});
 while(!quit){
  let w=readAt(root,'local/app/workflow.json');if(w.runId!==id||['stopping','stopped','failed','completed'].includes(w.state))break;
  if(w.state==='paused'){refreshOwned(root,id);await sleep(120);continue;}
  const index=w.plan.findIndex(s=>!w.completed.includes(s.name));if(index<0){const remaining=await terminateOwned(root,id,{includeController:false,grace:500});update(root,id,w=>['stopping','stopped'].includes(w.state)?w:({...w,state:remaining.length?'failed':'completed',error:remaining.length?'Some owned workers did not exit. Use Stop Search.':null,phase:'idle',step:'One search cycle completed',reason:'Completed. No repeat search is scheduled in On Demand.',finishedAt:stamp(),owned:remaining.map(record)}));break;}
  const stage=w.plan[index];let child;
  withControlLock(root,()=>{const current=readAt(root,'local/app/workflow.json');if(current.runId!==id||!['starting','running'].includes(current.state))return;
   child=spawn(process.execPath,[SELF,'--stage',root,id,String(index)],{cwd:root,detached:true,stdio:'inherit',env:{...process.env,CAREER_OPS_ROOT:root,CAREER_OPS_MANUAL:'1',APPLYSPACE_RUN_ID:id,APPLYSPACE_DISCOVERY_CACHE:stage.phase==='searching'?join(root,'local/app/cycles',id,'responses'):''}});
   const p=startedProcess(child.pid);current.state='running';current.phase=stage.phase;current.step=stage.name;current.stageWorker=record(p);current.owned=[...(current.owned||[]),...(p?[record(p)]:[])];writeAt(root,'local/app/workflow.json',current);writeStatus(root,current);
  });if(!child){await sleep(100);continue;}
  const result=await new Promise(resolve=>{let done=false;child.once('error',e=>{done=true;resolve({code:-1,error:e.message});});child.once('exit',(code,signal)=>{done=true;resolve({code,signal});});const tick=setInterval(()=>{if(done){clearInterval(tick);return;}refreshOwned(root,id);},120);});
  w=readAt(root,'local/app/workflow.json');if(w.runId!==id||quit||['stopping','stopped'].includes(w.state))break;
  if(w.state==='paused'){update(root,id,w=>({...w,stageWorker:null}));continue;}
  if(result.code!==0){update(root,id,w=>({...w,state:'failed',error:result.error||`${stage.name} ended with ${result.signal||result.code}. Saved work can be resumed.`,automaticBlocked:true}));break;}
  const reason=stage.phase==='evaluating'?readAt(root,'local/app/automation.json').queue?.pausedReason:null;
  if(reason){update(root,id,w=>({...w,state:'paused',reason,automaticBlocked:true}));continue;}
  update(root,id,w=>({...w,completed:[...new Set([...(w.completed||[]),stage.name])],stageWorker:null}));
 }
}
function refreshOwned(root,id){update(root,id,w=>({...w,owned:ownedProcesses(root,w).map(record),heartbeatAt:stamp()}));}
async function stage(root,id,index){
 // Parent registers this isolated process group before it can start network/provider work.
 for(let n=0;n<100;n++){const w=readAt(root,'local/app/workflow.json');if(w.runId!==id||['stopping','stopped','failed'].includes(w.state))return;if(w.stageWorker?.pid===process.pid&&w.state==='running')break;await sleep(20);}
 assertCycleAllowed(root);const w=readAt(root,'local/app/workflow.json');if(w.stageWorker?.pid!==process.pid)return;
 const plan=w.plan[index];const preload=pathToFileURL(join(dirname(SELF),'search-worker-preload.mjs')).href;const child=spawn(plan.bin,plan.args,{cwd:root,stdio:'inherit',env:{...process.env,CAREER_OPS_ROOT:root,CAREER_OPS_MANUAL:'1',APPLYSPACE_RUN_ID:id,NODE_OPTIONS:(process.env.NODE_OPTIONS||'')+' --import='+preload}});
 process.on('SIGTERM',()=>{try{child.kill('SIGTERM');}catch{}});
 const code=await new Promise(resolve=>{child.once('error',()=>resolve(1));child.once('exit',c=>resolve(c??1));});process.exitCode=code;
}
if(process.argv[1]&&resolve(process.argv[1])===SELF){const [flag,root,id,index]=process.argv.slice(2);if(flag==='--cycle')await cycle(root,id);if(flag==='--stage')await stage(root,id,Number(index));}
