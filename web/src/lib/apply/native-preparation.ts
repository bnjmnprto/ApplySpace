import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { execFileSync } from 'node:child_process';
import { careerOpsRoot } from '@/lib/career-ops';
import { masterDocumentRefusal } from '@/lib/master-document-policy.mjs';
import type { ApplyField } from './extract';
export function nativePreparationEnabled() {return !!masterDocumentRefusal(careerOpsRoot())&&existsSync(join(careerOpsRoot(),'local/tools/form-preparation.mjs'));}
export function nativeVerifiedAnswers(fields:ApplyField[],url:string,application?:string) {
 const root=careerOpsRoot();
 return JSON.parse(execFileSync(process.execPath,[join(root,'local/tools/form-preparation.mjs')],{windowsHide:true,cwd:root,input:JSON.stringify({fields,url,application}),encoding:'utf8',timeout:30000,maxBuffer:4000000}));
}
export function nativeApplicationReadiness(url:string,application?:string):{ready:boolean;blockers:string[];key:string} {
 const root=careerOpsRoot();
 return JSON.parse(execFileSync(process.execPath,[join(root,'local/tools/app-action.mjs'),'center-state',url,application||''],{windowsHide:true,cwd:root,encoding:'utf8',timeout:30000,maxBuffer:4000000}));
}
