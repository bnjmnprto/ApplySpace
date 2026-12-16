/** Persistent On Demand settings and a single process-owned search cycle. */
import {readFileSync,writeFileSync,renameSync,existsSync,mkdirSync} from 'node:fs';
import {join} from 'node:path';
import {execFileSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {homedir} from 'node:os';
import {getCareerOpsRoot} from '../../path-resolver.mjs';
import {beginCycle,pauseCycle,resumeCycle,stopCycle,controlSnapshot,refreshControlStatus,readAt,writeAt,withControlLock} from './search-controller.mjs';
const ROOT=getCareerOpsRoot();mkdirSync(join(ROOT,'local/app'),{recursive:true});
export const readJSON=(p,fallback={})=>readAt(ROOT,p,fallback);
export const writeJSON=(p,v)=>writeAt(ROOT,p,v);
export const settings=()=>({mode:'on-demand',category:'All Opportunities',...readJSON('local/app/preferences.json')});
export const workflow=()=>{const w=readJSON('local/app/workflow.json',{state:'idle'}),s=controlSnapshot(ROOT,w);return {...w,state:s.state,active:s.active,control:s};};
export function agentDefinition(mode,key,root=ROOT){
 const xml=s=>String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
 const scheduled=mode==='scheduled'&&key==='daily';
 const hours=[6,9,12,15,18,21];
 return `<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0"><dict>
<key>Label</key><string>local.careerops.${key}</string>
<key>ProgramArguments</key><array><string>${xml(process.execPath)}</string><string>${xml(join(root,'local/tools/operation.mjs'))}</string><string>${key==='daily'?'--scheduled':'--scheduled-evaluation'}</string></array>
<key>WorkingDirectory</key><string>${xml(root)}</string>
${scheduled?'<key>StartCalendarInterval</key><array>'+hours.map(h=>`<dict><key>Hour</key><integer>${h}</integer><key>Minute</key><integer>0</integer></dict>`).join('')+'</array>':''}
<key>EnvironmentVariables</key><dict><key>PATH</key><string>/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
<key>StandardOutPath</key><string>${xml(join(root,'local/logs/launchd-'+key+'.out'))}</string><key>StandardErrorPath</key><string>${xml(join(root,'local/logs/launchd-'+key+'.err'))}</string>
<key>Nice</key><integer>10</integer></dict></plist>\n`;
}
export function configureMode(mode){
 if(!['on-demand','on-launch','scheduled'].includes(mode))throw Error('Unknown operating mode');
 writeJSON('local/app/preferences.json',{...settings(),mode});
 const domain=`gui/${process.getuid()}`;
 for(const key of ['daily','eval']){const file=join(homedir(),`Library/LaunchAgents/local.careerops.${key}.plist`);try{execFileSync('/bin/launchctl',['bootout',`${domain}/local.careerops.${key}`],{stdio:'ignore'});}catch{}writeFileSync(file,agentDefinition(mode,key));execFileSync('/bin/launchctl',['bootstrap',domain,file],{stdio:'pipe'});}
 // A mode selection alone does not resume a stopped or paused cycle.
 refreshControlStatus(ROOT);return mode;
}
export function searchPlan(category='All Opportunities',evaluationOnly=false){
 const stage=(name,phase,bin,args)=>({name,phase,bin,args});
 if(category==='Career Pathways')return [stage('Expanded career pathway discovery','searching',process.execPath,['local/tools/internship-search.mjs','--pathways','--max','12']),stage('Refresh dashboard','refreshing',process.execPath,['local/tools/app-data.mjs','--write','--local-only'])];
 return [
 ...(!evaluationOnly&&category!=='Internships Only'?[stage('Employer search','searching','/bin/bash',['local/tools/daily-run.sh','--discovery-only'])]:[]),
 ...(!evaluationOnly?[stage('Internship intelligence','searching',process.execPath,['local/tools/internship-search.mjs'])]:[]),
 stage('Evaluation & document preparation','evaluating',process.execPath,['local/tools/eval-queue.mjs','--manual',...(category.startsWith('job:')?['--job',category.slice(4)]:category==='Internships Only'?['--internships']:[])]),
 stage('Refresh dashboard','refreshing',process.execPath,['local/tools/app-data.mjs','--write','--local-only'])];
}
export function startWorkflow(category='All Opportunities',evaluationOnly=false,{trigger='manual'}={}){const w=beginCycle(ROOT,searchPlan(category,evaluationOnly),{category,evaluationOnly,trigger});return w?'One search cycle started. Progress is saved; it will not repeat in On Demand.':'Automatic start is disabled. Use Run Search explicitly.';}
export async function controlWorkflow(action){if(action==='resume'){const w=readJSON('local/app/workflow.json');if(!w.plan){w.plan=searchPlan(w.category,w.evaluationOnly);w.runId=randomUUID();w.completed=(w.completed||[]).filter(n=>w.plan.some(s=>s.name===n));if(w.state==='cancelled')w.state='stopped';writeJSON('local/app/workflow.json',w);}}const s=action==='pause'?await pauseCycle(ROOT):action==='resume'?(await resumeCycle(ROOT),refreshControlStatus(ROOT)):await stopCycle(ROOT);return `${s.status}${s.detail?' · '+s.detail:''}`;}
if(process.argv[1]?.endsWith('/operation.mjs')){
 if(process.argv.includes('--configure'))console.log(configureMode(process.argv[process.argv.indexOf('--configure')+1]));
 if(process.argv.includes('--manual'))console.log(startWorkflow());
 if(process.argv.includes('--scheduled'))console.log(startWorkflow('All Opportunities',false,{trigger:'scheduled'}));
 // Retain the old label without creating a second independent AI queue or schedule.
 if(process.argv.includes('--scheduled-evaluation'))console.log('Evaluation belongs to the single requested discovery cycle; no independent worker started.');
}
