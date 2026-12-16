import {listTree} from '../../lib/walk-tree.mjs';import {withControlLock,readAt,processTable} from './search-controller.mjs';
import * as fs from 'node:fs';import {resolve,join,relative,dirname,isAbsolute} from 'node:path';import {createHash} from 'node:crypto';import {fileURLToPath} from 'node:url';
const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
export function codePath(path){return typeof path==='string'&&!isAbsolute(path)&&!path.split('/').some(p=>!p||p==='..'||p==='.')&&( /^(?:lib|providers|scripts|templates|tests|node_modules|web\/src|web\/tests|docs|local\/tools|local\/app\/src|local\/app\/icon|local\/monitor\/src)\//.test(path)||/^[^/]+\.mjs$/.test(path)||['package.json','package-lock.json','tracker-aliases.json','LICENSE'].includes(path)||/^config\/[^/]+\.example\.(?:yml|json)$/.test(path));}
export function makeEngineManifest(root){const files={};for(const p of listTree(root,{skip:(e,dir)=>e.name==='.git'||['local/app/build','local/engine-history','local/private','local/email','data','documents','reports','output'].includes(relative(root,join(dir,e.name)))})){const rel=relative(root,p).split('\\').join('/');if(codePath(rel))files[rel]={sha256:hash(fs.readFileSync(p)),mode:fs.statSync(p).mode&0o777}}const ordered=Object.fromEntries(Object.entries(files).sort(([a],[b])=>a.localeCompare(b)));return {version:1,id:hash(JSON.stringify(ordered)),files:ordered};}

function safeParent(root,path){let p=dirname(path);while(p!==root){if(fs.existsSync(p)&&fs.lstatSync(p).isSymbolicLink())throw Error('Symlinked Engine destination refused');if(p===dirname(p))throw Error('Engine path escaped workspace');p=dirname(p)}}
function atomicJSON(path,value){fs.writeFileSync(path+'.tmp',JSON.stringify(value),{mode:0o600});fs.renameSync(path+'.tmp',path)}
function restoreEntries(root,journal){
 const archive=fs.realpathSync(journal.archive);if(!archive.startsWith(root+'/local/engine-history/'))throw Error('Recovery archive escaped workspace');
 for(const item of [...journal.entries].reverse()){
  if(!codePath(item.path)&&item.path!=='engine-manifest.json')throw Error('Forbidden recovery target');const dest=join(root,item.path);safeParent(root,dest);
  if(item.existed){const stored=join(archive,item.path);if(fs.lstatSync(stored).isSymbolicLink())throw Error('Symlinked recovery file refused');fs.mkdirSync(dirname(dest),{recursive:true});fs.writeFileSync(dest,fs.readFileSync(stored),{mode:item.mode})}else fs.rmSync(dest,{force:true});fs.rmSync(dest+'.update.tmp',{force:true});
 }
}
function loadJournal(path){const journal=JSON.parse(fs.readFileSync(path));const entries=path+'.entries';if(fs.existsSync(entries)){const lines=fs.readFileSync(entries,'utf8').split('\n');lines.pop();journal.entries.push(...lines.filter(Boolean).map(line=>JSON.parse(line)))}return journal}
export function recoverEngine(root,{confirmed=false}={}){
 if(!confirmed)throw Error('Explicit update recovery confirmation required');root=fs.realpathSync(root);
 return withControlLock(root,()=>{
  const lock=join(root,'local/update.lock'),file=join(root,'local/update-transaction.json');if(!fs.existsSync(lock)&&!fs.existsSync(file))return {recovered:false};
  const journal=fs.existsSync(file)?loadJournal(file):null,owner=readAt(root,'local/update.lock/owner.json',journal?.owner||{}),live=processTable().find(p=>p.pid===owner.pid);
  if(live&&(!owner.birth||live.birth===owner.birth))throw Error('An Engine update is still active; wait for it to finish');
  if(journal)restoreEntries(root,journal);fs.rmSync(file,{force:true});fs.rmSync(file+'.tmp',{force:true});fs.rmSync(file+'.entries',{force:true});fs.rmSync(lock,{recursive:true,force:true});return {recovered:true};
 });
}
export function updateEngine({source,root,confirmed=false,backup},io=fs){
 if(confirmed!==true)throw Error('Explicit confirmation required for local Engine update');source=fs.realpathSync(source);root=fs.realpathSync(root);if(source===root||!fs.existsSync(join(root,'local/workspace.json')))throw Error('A separate owned application workspace is required');
 recoverEngine(root,{confirmed:true});
 const active=w=>['running','starting','paused','pausing','stopping','cancelling'].includes(w.state);
 if(active(readAt(root,'local/app/workflow.json')))throw Error('Stop all processing before updating the Engine');if(readAt(root,'local/email/status.json').busy)throw Error('Stop email synchronization before updating');
 const manifest=JSON.parse(fs.readFileSync(join(source,'engine-manifest.json'))),oldPath=join(root,'engine-manifest.json'),old=fs.existsSync(oldPath)?JSON.parse(fs.readFileSync(oldPath)):{files:{}};
 if(manifest.version!==1||!manifest.id||!manifest.files||hash(JSON.stringify(manifest.files))!==manifest.id)throw Error('Engine manifest is incompatible or corrupted');
 for(const [path,record] of Object.entries(manifest.files)){
  if(!codePath(path))throw Error('User-layer path is forbidden in Engine updates');const p=join(source,path);if(fs.lstatSync(p).isSymbolicLink()||!fs.realpathSync(p).startsWith(source+'/')||hash(fs.readFileSync(p))!==record.sha256)throw Error('Bundled Engine file integrity failed');safeParent(root,join(root,path));if(fs.existsSync(join(root,path))&&fs.lstatSync(join(root,path)).isSymbolicLink())throw Error('Symlinked Engine destination refused');
 }
 if(manifest.id===old.id&&Object.entries(manifest.files).every(([p,v])=>fs.existsSync(join(root,p))&&hash(fs.readFileSync(join(root,p)))===v.sha256))return {ok:true,files:0,message:'Engine already matches this application; no changes made.'};
 if(['local/app/document.lock','local/private-lock','local/recovery.lock'].some(p=>fs.existsSync(join(root,p))))throw Error('Wait for document/private updates and recovery to finish');
 const lock=join(root,'local/update.lock'),journalPath=join(root,'local/update-transaction.json'),owner=processTable().find(p=>p.pid===process.pid)||{pid:process.pid};
 withControlLock(root,()=>{if(active(readAt(root,'local/app/workflow.json')))throw Error('Stop processing before updating');fs.mkdirSync(lock);atomicJSON(join(lock,'owner.json'),owner)});
 let clean=false,journal=null;
 try{
  const backupResult=backup?.();if(!backupResult?.verified)throw Error('A verified private data backup is required before updating');
  const archive=join(root,'local/engine-history',Date.now()+'-'+String(old.id||'initial').slice(0,12));safeParent(root,join(archive,'entry'));fs.mkdirSync(archive,{recursive:true,mode:0o700});journal={version:1,owner,archive,dataBackup:backupResult.path,entries:[]};atomicJSON(journalPath,journal);
  const remember=path=>{const dest=join(root,path);safeParent(root,dest);const existed=fs.existsSync(dest),mode=existed?fs.statSync(dest).mode&0o777:0o600;if(existed){fs.mkdirSync(dirname(join(archive,path)),{recursive:true,mode:0o700});fs.writeFileSync(join(archive,path),fs.readFileSync(dest),{mode:0o600})}const entry={path,existed,mode};journal.entries.push(entry);fs.appendFileSync(journalPath+'.entries',JSON.stringify(entry)+'\n',{mode:0o600});return dest};
  for(const path of [...new Set([...Object.keys(manifest.files),...Object.keys(old.files||{})])]){
   if(!codePath(path))throw Error('Previous Engine manifest included a forbidden path');const dest=remember(path);if(manifest.files[path]){fs.mkdirSync(dirname(dest),{recursive:true,mode:0o700});io.writeFileSync(dest+'.update.tmp',fs.readFileSync(join(source,path)),{mode:manifest.files[path].mode});fs.renameSync(dest+'.update.tmp',dest)}else fs.rmSync(dest,{force:true});
  }
  remember('engine-manifest.json');io.writeFileSync(oldPath+'.update.tmp',JSON.stringify(manifest),{mode:0o600});fs.renameSync(oldPath+'.update.tmp',oldPath);fs.writeFileSync(join(archive,'UPDATE.json'),JSON.stringify({oldId:old.id,newId:manifest.id,dataBackup:backupResult.path,at:new Date().toISOString()}),{mode:0o600});clean=true;return {ok:true,files:Object.keys(manifest.files).length,rollback:archive,dataBackup:backupResult.path};
 }catch(error){if(journal)restoreEntries(root,journal);clean=true;throw error}finally{if(clean){fs.rmSync(journalPath,{force:true});fs.rmSync(journalPath+'.tmp',{force:true});fs.rmSync(journalPath+'.entries',{force:true});fs.rmSync(lock,{recursive:true,force:true})}}
}

if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
 try{const input=JSON.parse(fs.readFileSync(0,'utf8'));if(input.action==='manifest'){fs.writeFileSync(join(input.root,'engine-manifest.json'),JSON.stringify(makeEngineManifest(input.root)));console.log(JSON.stringify({ok:true}));}else{const {recoveryAction}=await import('./reliability.mjs');const result=updateEngine({...input,backup:()=>{const result=recoveryAction(input.root,'backup',{folder:input.backupFolder});return {...result,verified:true}}});console.log(JSON.stringify(result))}}catch(error){console.log(JSON.stringify({ok:false,message:error.message}));process.exitCode=2}
}
