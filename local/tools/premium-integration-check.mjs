import {cpSync, mkdtempSync, readFileSync, realpathSync, rmSync} from 'node:fs';
import {dirname, join, resolve} from 'node:path';
import {tmpdir} from 'node:os';
import {fileURLToPath} from 'node:url';
import {execFileSync} from 'node:child_process';
import assert from 'node:assert/strict';
import {postingCSV} from '../browser-import/popup.mjs';

if (process.argv.length !== 3) {
  throw new Error('Usage: node local/tools/premium-integration-check.mjs <packaged Demo Engine>');
}
const source = dirname(dirname(dirname(fileURLToPath(import.meta.url))));
const engine = resolve(process.argv[2]);
const marker = JSON.parse(readFileSync(join(engine, 'local/workspace.json'), 'utf8'));
assert.equal(marker.demo, true, 'Use the packaged Demo Engine');
const root = realpathSync(mkdtempSync(join(tmpdir(), 'applyspace-premium-demo-')));
process.on('exit', () => rmSync(root, {recursive: true, force: true}));
cpSync(engine, root, {recursive: true});
cpSync(join(source, 'local/tools'), join(root, 'local/tools'), {recursive: true});
cpSync(join(source, 'local/browser-import'), join(root, 'local/browser-import'), {recursive: true});
const env={...process.env,CAREER_OPS_ROOT:root,APPLYSPACE_DEMO:'1',NODE_OPTIONS:'--import='+JSON.stringify(join(root,'local/tools/demo-network-fence.mjs'))},run=(file,args=[],input)=>execFileSync(process.execPath,[join(root,'local/tools',file),...args],{cwd:root,env,input:input===undefined?undefined:JSON.stringify(input),encoding:'utf8',timeout:60000});const action=(cmd,input={})=>JSON.parse(run('premium-action.mjs',[cmd,'--stdin'],input));
run('workspace-initialize.mjs',[root,'--demo','--reset-demo']);run('app-data.mjs',['--write','--local-only']);let data=JSON.parse(readFileSync(join(root,'local/app/data.json'))),before=readFileSync(join(root,'config/profile.yml'),'utf8');const tracked=readFileSync(join(root,'data/applications.md'),'utf8');
assert.equal(data.count,undefined);assert.equal(data.workflowIntelligence.populations.active.count,data.workflowIntelligence.populations['active-jobs'].count+data.workflowIntelligence.populations.internships.count);console.log('PASS real snapshot partitions active employment and student opportunities');
const row={company:'Import Test Employer',title:'Data Science Internship',url:'https://example.org/import-test',description:'SYNTHETIC employer posting. Fully remote in Maryland. Python and SQL required. Currently enrolled masters students accepted.'};const csv=postingCSV(row),p=action('import-preview',{format:'csv',text:csv});assert.equal(p.rows.length,1);assert.throws(()=>action('import-save',{csv,ids:[p.rows[0].id],confirmed:false}));action('import-save',{csv,ids:[p.rows[0].id],confirmed:true});run('app-data.mjs',['--write','--local-only']);data=JSON.parse(readFileSync(join(root,'local/app/data.json')));const imported=data.jobs.find(j=>j.company===row.company);assert(imported);assert.equal(imported.status,'Discovered');assert.equal(imported.category,'Internship');assert.equal(action('import-preview',{format:'csv',text:csv}).rows[0].duplicate,true);assert.equal(readFileSync(join(root,'data/applications.md'),'utf8'),tracked);console.log('PASS reviewed CSV import appears in shared real snapshot with category and no tracker submission');
let j=data.jobs.find(j=>j.workflow.active&&!j.trackerNum),input={jobId:j.id,target:'Preparing',expectedStage:j.workflow.stage,expectedStatus:j.status,confirmed:true};action('board-move',input);run('app-data.mjs',['--write','--local-only']);data=JSON.parse(readFileSync(join(root,'local/app/data.json')));j=data.jobs.find(x=>x.id===j.id);assert.equal(j.workflow.stage,'Preparing');assert.throws(()=>action('board-move',{...input,target:'Applied',expectedStage:'Preparing'}));assert.throws(()=>action('board-move',{...input,target:'Ready to apply',expectedStage:'Preparing'}));assert.equal(readFileSync(join(root,'data/applications.md'),'utf8'),tracked);console.log('PASS real board transition persists Preparing but refuses simulated submission/readiness');
action('calendar-save',{jobId:j.id,title:'Synthetic interview',kind:'Interview',start:'2027-02-01T14:00:00Z',end:'2027-02-01T15:00:00Z',confirmed:true});assert(action('read').events.some(e=>e.kind==='Interview'));action('skill-save',{skill:'SQL',status:'Practicing',evidence:'Synthetic exercise',confirmed:true});const plan=action('interview-plan',{jobId:j.id});action('interview-plan-save',{jobId:j.id,completed:[plan.checklist[0]],confirmed:true});assert.equal(action('interview-plan',{jobId:j.id}).completed.length,1);assert.equal(readFileSync(join(root,'config/profile.yml'),'utf8'),before);assert.equal(readFileSync(join(root,'data/applications.md'),'utf8'),tracked);console.log('PASS calendar, skills and interview preparations persist independently without altering source facts or tracker');
const latest=action('read');assert(latest.groups.length>=9);assert(latest.employers.some(e=>e.company===row.company));assert.throws(()=>action('import-fetch',{url:'https://example.org'}));console.log('PASS recommendations/employer profiles derive imported records and Demo refuses network access');
console.log('All premium workflow integration checks passed in an isolated Demo workspace.');
