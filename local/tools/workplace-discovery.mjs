/** Native manual search entry: keep legacy filters untouched; explicit preferences get a per-run configuration. */
import {readFileSync,mkdirSync,writeFileSync,unlinkSync} from 'node:fs';import {join} from 'node:path';import {spawn} from 'node:child_process';import * as yaml from 'js-yaml';import {getCareerOpsRoot} from '../../path-resolver.mjs';import {workplacePreferences} from './workplace.mjs';
export function discoveryConfig(config,profile){
 if(!profile.workplace)return config;
 const prefs=workplacePreferences(profile),enabled=['remote','hybrid','onsite'].filter(k=>prefs.arrangements[k]!=='excluded');
 // Broaden only explicit new-user/multiple-arrangement configurations. Exact eligibility is
 // applied from employer descriptions before evaluation; unknown geography remains reviewable.
 return {...config,location_filter:enabled.length===1&&enabled[0]==='remote'?{allow:['Remote','Work from home','Work from anywhere','Telecommute','Home based','Nationwide'],strict:false}:undefined};
}
if(process.argv[1]?.endsWith('workplace-discovery.mjs')){
 const root=getCareerOpsRoot(),profile=yaml.load(readFileSync(join(root,'config/profile.yml'),'utf8')),config=yaml.load(readFileSync(join(root,'portals.yml'),'utf8'));
 const folder=join(root,'local/app/cycles',process.env.APPLYSPACE_RUN_ID||'manual-discovery');mkdirSync(folder,{recursive:true,mode:0o700});const file=join(folder,'workplace-portals-'+process.pid+'.yml');writeFileSync(file,yaml.dump(discoveryConfig(config,profile)),{mode:0o600});
 const p=spawn(process.execPath,[join(root,'scan.mjs'),...process.argv.slice(2)],{cwd:root,env:{...process.env,CAREER_OPS_PORTALS:file},stdio:'inherit'});for(const signal of ['SIGTERM','SIGINT'])process.on(signal,()=>p.kill(signal));p.on('error',e=>{try{unlinkSync(file)}catch{}console.error(e.message);process.exitCode=2});p.on('exit',code=>{try{unlinkSync(file)}catch{}process.exitCode=code??2});
}
