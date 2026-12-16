import { readFileSync,writeFileSync,mkdirSync,renameSync,chmodSync,existsSync } from 'node:fs';
import { join } from 'node:path';
import { randomBytes,createCipheriv,createDecipheriv,randomUUID,createHash } from 'node:crypto';
import { verifiedProfile,graduationLabel } from './verified-profile.mjs';
const sensitive=/authoriz|sponsor|visa|citizen|legal|disab|veteran|race|ethnic|gender|demograph|criminal|salary|compensation|consent|terms|agreement|signature|attest|acknowledg|background check|certif.*accur/i;
export const requiresPersonalReview=q=>sensitive.test(q);
export const questionKey=q=>String(q).normalize('NFKC').toLowerCase().replace(/\s+/g,' ').trim();
export const identityKey=j=>createHash('sha256').update(JSON.stringify([j.id,j.url,j.company,j.title])).digest('hex');
export function readVault(root) {
 const dir=join(root,'local/private'),file=join(dir,'answers.enc');
 if(!existsSync(file))return {version:1,answers:[],applications:{},practice:{},followups:{}};
 const key=readFileSync(join(dir,'answers.key'));const data=JSON.parse(readFileSync(file,'utf8'));
 const decipher=createDecipheriv('aes-256-gcm',key,Buffer.from(data.iv,'hex'));decipher.setAuthTag(Buffer.from(data.tag,'hex'));
 return JSON.parse(Buffer.concat([decipher.update(Buffer.from(data.body,'hex')),decipher.final()]).toString('utf8'));
}
export function writeVault(root,value) {
 const dir=join(root,'local/private');mkdirSync(dir,{recursive:true,mode:0o700});chmodSync(dir,0o700);
 const path=join(dir,'answers.key');if(!existsSync(path))writeFileSync(path,randomBytes(32),{flag:'wx',mode:0o600});chmodSync(path,0o600);
 const iv=randomBytes(12),cipher=createCipheriv('aes-256-gcm',readFileSync(path),iv);
 const body=Buffer.concat([cipher.update(JSON.stringify(value),'utf8'),cipher.final()]);
 const tmp=join(dir,`answers.${process.pid}.${randomUUID()}.tmp`);writeFileSync(tmp,JSON.stringify({iv:iv.toString('hex'),tag:cipher.getAuthTag().toString('hex'),body:body.toString('hex')}),{mode:0o600});renameSync(tmp,join(dir,'answers.enc'));chmodSync(join(dir,'answers.enc'),0o600);
}
export function profileAnswers(root) {
 const p=verifiedProfile(root),c=p.candidate||{};
 const basic=Object.entries({name:c.full_name,email:c.email,phone:c.phone,location:c.location,linkedin:c.linkedin,github:c.github,portfolio:c.portfolio_url,graduation:graduationLabel(root)})
 .filter(([,value])=>value&&value!=='unverified').map(([id,value])=>({id:'profile-'+id,question:id==='graduation'?'Expected MS graduation':id,value,scope:'profile',context:'Verified profile',source:'config/profile.yml',status:'confirmed',revision:1,personalReview:requiresPersonalReview(id),history:[]}));
 const cv=readFileSync(join(root,'cv.md'),'utf8'),section=name=>cv.split('## '+name+'\n')[1]?.split('\n## ')[0]?.trim();
 const facts=[['education',section('Education'),'cv.md — Education'],['employment history',section('Experience'),'cv.md — Experience'],['skills',section('Skills'),'cv.md — Skills'],['compensation expectation',p.compensation?JSON.stringify(p.compensation):null,'config/profile.yml — compensation'],['work authorization',p.location?.authorized_in?.join(', '),'config/profile.yml — location'],['sponsorship',typeof p.location?.needs_sponsorship==='boolean'?String(p.location.needs_sponsorship):null,'config/profile.yml — location']];
 return [...basic,...facts.filter(([,value])=>value).map(([question,value,source])=>({id:'verified-'+question.replaceAll(' ','-'),question,value,scope:'profile',context:'Verified profile',source,status:'confirmed',revision:1,personalReview:requiresPersonalReview(question),history:[]}))];
}
export function listAnswers(root) {const saved=readVault(root).answers;return [...profileAnswers(root).filter(a=>!saved.some(s=>s.id===a.id)),...saved];}
export function editAnswer(root,input,job) {
 if(typeof input.question!=='string'||!input.question.trim()||input.question.length>1500||typeof input.value!=='string'||input.value.length>12000)throw Error('Enter a question and an answer within the field limits.');
 if(!['application','profile'].includes(input.scope))throw Error('Choose the reuse scope.');
 if(input.scope==='application'&&!job)throw Error('Choose an application for this answer.');
 const v=readVault(root),old=v.answers.find(a=>a.id===input.id)||profileAnswers(root).find(a=>a.id===input.id);if(input.id&&!old)throw Error('Answer changed. Reload before editing.');
 if(old?.id.startsWith('profile-')&&(input.scope!=='profile'||input.question!==old.question))throw Error('Verified profile fields must retain their question and profile scope.');
 if(input.scope==='profile'&&!/^(?:name|email|phone|location|linkedin|github|portfolio|expected MS graduation|education|employment history|skills|availability|compensation expectation|work authorization|sponsorship)$/i.test(input.question.trim()))throw Error('Employer-specific questions require application-only scope. Profile reuse is limited to factual profile fields.');
 if(old&&old.revision!==input.revision)throw Error('Answer changed since it was opened. Reload before saving.');
 const answer={id:old?.id||randomUUID(),question:input.question.trim(),value:input.value.trim(),scope:input.scope,context:input.scope==='application'?identityKey(job):'Verified profile',jobId:input.scope==='application'?job.id:null,status:'draft',revision:(old?.revision||0)+1,source:'Candidate entered; confirmation required',personalReview:requiresPersonalReview(input.question),updatedAt:new Date().toISOString(),history:[...(old?.history||[]),...(old?[{...old,history:undefined}]:[])]};
 v.answers=[...v.answers.filter(a=>a.id!==answer.id),answer];writeVault(root,v);return answer;
}
export function confirmAnswer(root,id,revision) {
 const v=readVault(root),a=v.answers.find(a=>a.id===id);if(!a||a.revision!==revision||!a.value)throw Error('Save and review the current answer before confirming.');
 if(id.startsWith('profile-')) {
   const fields={name:'full_name',email:'email',phone:'phone',location:'location',linkedin:'linkedin',github:'github',portfolio:'portfolio_url'},key=id.slice(8);
   const path=join(root,'config/profile.yml'),text=readFileSync(path,'utf8');let updated=text;
   if(key==='graduation') {
    const m=a.value.match(/^(January|February|March|April|May|June|July|August|September|October|November|December) (20\d\d)$/);if(!m)throw Error('Use a full month and year, such as December 2027.');
    const month=String(['January','February','March','April','May','June','July','August','September','October','November','December'].indexOf(m[1])+1).padStart(2,'0');
    updated=text.replace(/^(  graduation_month:)\s*[^\n]+/m,`$1 "${m[2]}-${month}"`);
    const old=graduationLabel(root);for(const file of ['cv.md','modes/_profile.md']) {const p=join(root,file);if(existsSync(p)){const content=readFileSync(p,'utf8');writeFileSync(p,content.replaceAll('expected '+old,'expected '+a.value).replaceAll('Expected '+old,'Expected '+a.value));}}
   } else {
    if(!fields[key])throw Error('Unsupported profile field.');
    if(/[\n\r]/.test(a.value)||key==='email'&&!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(a.value))throw Error('Enter a valid single-line profile value.');
    if(['github','linkedin','portfolio'].includes(key)&&a.value&&!/^https:\/\//.test(a.value))throw Error('Use a complete HTTPS profile URL.');
    const re=new RegExp('^(  '+fields[key]+':)\\s*[^\\n]+','m');if(!re.test(text))throw Error('Profile field is missing. Review its source before changing it.');
    updated=text.replace(re,(_,label)=>label+' '+JSON.stringify(a.value));
   }
   if(updated===text&&profileAnswers(root).find(p=>p.id===id)?.value!==a.value)throw Error('Profile update could not be matched.');
   writeFileSync(path,updated);
 }
 a.status='confirmed';a.source='Candidate confirmed '+new Date().toISOString();writeVault(root,v);return a;
}
/** Exact question and application identity only. Sensitive fields are never reused automatically. */
export function reusableAnswer(answers,question,job) {
 if(requiresPersonalReview(question))return null;
 const matched=answers.filter(a=>a.status==='confirmed'&&questionKey(a.question)===questionKey(question)&&(a.scope==='application'?a.context===identityKey(job):a.scope==='profile'));
 return matched.length===1?matched[0]:null;
}
