import {candidateFromProfile} from './candidate-match.mjs';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';import {join} from 'node:path';import {getCareerOpsRoot} from '../../path-resolver.mjs';import * as yaml from 'js-yaml';
import {marketSnapshot,marketCSV} from './market-intelligence.mjs';
const root=getCareerOpsRoot(),read=(p,f)=>{try{return JSON.parse(readFileSync(join(root,p),'utf8'))}catch{return f}};
const data=read('local/app/data.json',{jobs:[]}),opps=read('local/app/opportunities.json',[]),profile=yaml.load(readFileSync(join(root,'config/profile.yml'),'utf8'))||{};
const candidate=candidateFromProfile(profile,readFileSync(join(root,'cv.md'),'utf8'));
const filters=process.argv[2]?JSON.parse(process.argv[2]):{},snapshot=marketSnapshot(data.jobs.map(j=>({...j,description:opps.find(o=>o.url===j.url)?.description||''})),filters,candidate);
if(process.argv[3]==='export'){const dir=join(root,'local/exports');mkdirSync(dir,{recursive:true,mode:0o700});const base=join(dir,'market-'+new Date().toISOString().replace(/[:.]/g,'-'));writeFileSync(base+'.json',JSON.stringify(snapshot,null,2),{mode:0o600});writeFileSync(base+'.csv',marketCSV(snapshot),{mode:0o600});console.log(JSON.stringify({path:base+'.json',csv:base+'.csv'}));}else console.log(JSON.stringify(snapshot));
