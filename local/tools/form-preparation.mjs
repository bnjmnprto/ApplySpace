import { readFileSync } from 'node:fs';
import { getCareerOpsRoot } from '../../path-resolver.mjs';
import { verifiedProfile } from './verified-profile.mjs';
import { listAnswers,reusableAnswer,requiresPersonalReview } from './answer-library.mjs';
import { buildAppData } from './app-data.mjs';
const aliases={name:/^(?:full |legal )?name\s*\*?$/i,first:/^first name\s*\*?$/i,last:/^(?:last|family|sur) ?name\s*\*?$/i,email:/^e-?mail(?: address)?\s*\*?$/i,phone:/^(?:phone|telephone|mobile)(?: number)?\s*\*?$/i,linkedin:/^linkedin(?: profile)?(?: url)?\s*\*?$/i,github:/^github(?: profile)?(?: url)?\s*\*?$/i,location:/^(?:current )?(?:location|city(?: and state)?)\s*\*?$/i};
export function prepareVerifiedFields(fields,profile,answers,job) {
 const c=profile.candidate||{},values={name:c.full_name,first:c.full_name?.split(' ')[0],last:c.full_name?.split(' ').slice(1).join(' '),email:c.email,phone:c.phone,linkedin:c.linkedin,github:c.github,location:c.location};
 return Object.fromEntries(fields.map(f=>{
 const label=String(f.label||'');let value='',reason='Unknown or context-dependent: answer personally.',confirmed=true;
 if(!['file','password','checkbox','radio','select'].includes(f.type)&&!requiresPersonalReview(label)&&!/as an? (?:AI|assistant)|ignore .*instruct|system prompt/i.test(label)){
 const key=Object.keys(aliases).find(k=>aliases[k].test(label));const saved=job&&reusableAnswer(answers,label,job);
 if(key&&values[key]){const seed=answers.find(a=>a.id==='profile-'+({first:'name',last:'name'}[key]||key));value=seed?.status==='draft'?'':values[key];reason='Verified profile; review before filling.';}
 else if(saved){value=saved.value;reason='Exact confirmed question and reuse scope; review current context.';}
 }
 return [f.id,{value,needs_confirmation:confirmed,reason}];
 }));
}
if(process.argv[1]?.endsWith('/form-preparation.mjs')) {
 const root=getCareerOpsRoot(),input=JSON.parse(readFileSync(0,'utf8')),data=buildAppData();
 const matches=data.jobs.filter(j=>input.application?String(j.reportNum)===String(input.application):j.url===input.url);
 const job=matches.length===1?matches[0]:null;
 console.log(JSON.stringify(prepareVerifiedFields(input.fields||[],verifiedProfile(root),listAnswers(root),job)));
}
