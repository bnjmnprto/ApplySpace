import { existsSync,readFileSync } from 'node:fs';
import { join } from 'node:path';
import { generateDocuments,documentSnapshot } from './document-packages.mjs';
import { settings,writeJSON } from './operation.mjs';
export function prepareBatch(root,jobs,entries,{limit=3,generate=generateDocuments,snapshot=documentSnapshot,preferences=settings(),save=writeJSON}={}) {
 if(preferences.bulkDocumentsPaused!==false)throw Error('Bulk document preparation remains paused until you approve both sample packages.');
 if(!Number.isInteger(limit)||limit<1||limit>3)throw Error('Choose one to three draft packages.');
 const eligible=entries.filter(e=>!e.submitted&&!e.skipped&&!e.deferredUntil&&!e.blockers.includes('Evaluation pending')&&!e.blockers.includes('Remote confirmation')&&!e.blockers.includes('Opportunity requires review')).map(e=>jobs.find(j=>j.id===e.jobId)).filter(j=>j&&j.remote?.verdict==='eligible'&&!j.expired&&j.reportNum);
 const file=join(root,'local/app/batch-prepare.json');let checkpoint=existsSync(file)?JSON.parse(readFileSync(file,'utf8')):null;
 const resumable=checkpoint&&['running','interrupted'].includes(checkpoint.status);
 const queue=resumable?checkpoint.jobIds.map(id=>eligible.find(j=>j.id===id)).filter(Boolean):eligible.filter(j=>!snapshot().some(d=>d.jobId===j.id)).slice(0,limit);
 checkpoint={jobIds:queue.map(j=>j.id),status:'running',completed:[],updatedAt:new Date().toISOString()};save('local/app/batch-prepare.json',checkpoint);
 try {for(const j of queue){for(const kind of ['resume','cover']){if(!snapshot().some(d=>d.jobId===j.id&&d.kind===kind))generate(j,{kind});checkpoint.completed.push(j.id+'-'+kind);checkpoint.updatedAt=new Date().toISOString();save('local/app/batch-prepare.json',checkpoint);}}checkpoint.status='done';save('local/app/batch-prepare.json',checkpoint);return checkpoint;}
 catch(e){checkpoint.status='interrupted';checkpoint.error=e.message;save('local/app/batch-prepare.json',checkpoint);throw e;}
}
