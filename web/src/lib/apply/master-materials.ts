import { careerOpsRoot, findApplication, readReport } from '@/lib/career-ops';
import { reportNumberFor } from '@/lib/apply-checklist.mjs';
import { masterDocumentRefusal } from '@/lib/master-document-policy.mjs';
import { buildUploadPlan, documentJobId } from '@/lib/approved-materials.mjs';
export function applicationMaterialPlan(opts: {application?:string;url?:string}) {
 const root=careerOpsRoot();if(!masterDocumentRefusal(root))return null;
 const app=opts.application?findApplication(opts.application):null;
 const report=opts.application?readReport(opts.application):null;
 const reportNum=opts.application?reportNumberFor(opts.application,app,report?.file??null):null;
 const jobId=documentJobId(root,{reportNum:reportNum?String(reportNum):undefined,url:opts.application?undefined:opts.url});
 if(!jobId)return {jobId:'',files:[],requirements:{},errors:['No uniquely matched master-based application package. Prepare and approve its documents in Career Ops.'],ready:false,token:''};
 return buildUploadPlan(root,jobId);
}
