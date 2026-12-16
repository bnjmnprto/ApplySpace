import { uploadFieldAssignments } from '@/lib/approved-materials.mjs';
import { applicationMaterialPlan } from '@/lib/apply/master-materials';
import { getSession } from '@/lib/apply/session';
import { readJsonObject } from '@/lib/json-body';
export const runtime='nodejs';
export const dynamic='force-dynamic';
export async function POST(req:Request) {
 const body=await readJsonObject<{sessionId?:string;application?:string}>(req);
 if(!body||typeof body.sessionId!=='string'||(body.application!==undefined&&typeof body.application!=='string'))return Response.json({error:'Valid sessionId required'},{status:400});
 const session=getSession(body.sessionId);if(!session)return Response.json({error:'Application session expired'},{status:404});
 try {const plan=applicationMaterialPlan({application:body.application,url:session.url});if(plan?.ready){try{uploadFieldAssignments(plan.files,session.fields);}catch(e){plan.ready=false;plan.errors.push(e instanceof Error?e.message:'Upload fields need review');}}return Response.json({required:plan!==null,plan});}
 catch(e){return Response.json({error:e instanceof Error?e.message:'Could not read document approvals'},{status:409});}
}
