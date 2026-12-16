/** Capture detached descendants at the spawn boundary before their parent can exit. */
import childProcess from 'node:child_process';
import {syncBuiltinESMExports} from 'node:module';
import {appendFileSync,mkdirSync} from 'node:fs';
import {join} from 'node:path';
import {withControlLock,assertCycleAllowed,processTable} from './search-controller.mjs';
const root=process.env.CAREER_OPS_ROOT,id=process.env.APPLYSPACE_RUN_ID;
if(root&&id){
 assertCycleAllowed(root);
 const folder=join(root,'local/app/cycles',id);mkdirSync(folder,{recursive:true,mode:0o700});
 let depth=0;const register=fn=>function(...args){if(depth)return fn.apply(childProcess,args);return withControlLock(root,()=>{
  assertCycleAllowed(root);let child;depth++;try{child=fn.apply(childProcess,args);}finally{depth--;}if(!child?.pid)return child;
  let p;for(let n=0;n<50;n++){p=processTable().find(p=>p.pid===child.pid);if(!p||!/^\([^)]*\)$/.test(p.command))break;Atomics.wait(new Int32Array(new SharedArrayBuffer(4)),0,0,10);}
  if(p)appendFileSync(join(folder,'worker-ledger.jsonl'),JSON.stringify({pid:p.pid,ppid:p.ppid,pgid:p.pgid,birth:p.birth,identity:p.identity,spawnRegistered:true})+'\n',{mode:0o600});return child;
 });};
 for(const name of ['spawn','fork','execFile','exec'])childProcess[name]=register(childProcess[name]);
 syncBuiltinESMExports();
}
