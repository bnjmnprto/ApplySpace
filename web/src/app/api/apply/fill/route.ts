import { nativePreparationEnabled,nativeApplicationReadiness } from "@/lib/apply/native-preparation";
import { applicationMaterialPlan } from "@/lib/apply/master-materials";
import { fillSession, handoffSession, getSession, refusedDestination } from "@/lib/apply/session";
import { unsupportedSessionJson } from "@/lib/apply/unsupported-ats.mjs";
import { resolveSessionCv, uploadNameForCv } from "@/lib/apply/cv";
import { handoffDecision } from "@/lib/apply/handoff-gate.mjs";
import { prepareFillAnswers, readApplyProfile } from "@/lib/apply/blank-unknown.mjs";
import { careerOpsRoot } from "@/lib/career-ops";
import type { ApplyField } from "@/lib/apply/extract";
import type { ApplyIssue } from "@/lib/apply/issue";
import { readJsonObject } from "@/lib/json-body";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export const maxDuration = 120;

// Fill the real form behind the scenes (headed-but-off-screen), screenshotting
// each step for the "behind the scenes" strip, then bring the window to the front
// so the HUMAN reviews and submits. NEVER submits — there is no submit path here.
export async function POST(req: Request) {
  const body = await readJsonObject<{ sessionId?: string; answers?: Record<string, string>; fields?: ApplyField[]; edited?: string[]; handoff?: boolean; company?: string; application?: string; documentToken?: string }>(req);
  if (!body) return Response.json({ error: "bad json" }, { status: 400 });
  const { sessionId, answers = {}, fields = [], handoff, company, application } = body;
  const edited = Array.isArray(body.edited) ? body.edited.filter((id): id is string => typeof id === "string") : [];
  if (!sessionId) return Response.json({ error: "sessionId required" }, { status: 400 });
  if (company !== undefined && typeof company !== "string") {
    return Response.json({ error: "company must be a string" }, { status: 400 });
  }
  if (application !== undefined && typeof application !== "string") {
    return Response.json({ error: "application must be a string" }, { status: 400 });
  }

  // Resolve the tailored CV server-side (never trust a client path): by the
  // offer's company if known, else best-effort from the form title.
  const session = getSession(sessionId);
  let material;
  try {material=applicationMaterialPlan({application,url:session?.url});} catch(e) {return Response.json({error:e instanceof Error?e.message:"Document state unreadable"},{status:409});}
  if(material && (!material.ready || typeof body.documentToken !== "string" || body.documentToken !== material.token))return Response.json({error:"Review the exact current approved upload files before filling.",materials:material},{status:409});
  if(nativePreparationEnabled() && session) {
    try {const readiness=nativeApplicationReadiness(session.url,application);if(!readiness.ready)return Response.json({error:'Resolve Application Center review blockers before filling: '+readiness.blockers.join(', ')},{status:409});}
    catch(e){return Response.json({error:e instanceof Error?e.message:'Application readiness unavailable'},{status:409});}
  }
  const cvPath = material ? undefined : (await resolveSessionCv({ company, application, title: session?.title, url: session?.url })) ?? undefined;

  try {
    const cvUploadName = cvPath ? uploadNameForCv({ application, title: session?.title }) : undefined;
    const safeAnswers = prepareFillAnswers({
      fields,
      answers,
      profile: readApplyProfile(careerOpsRoot()),
      edited,
    });
    // A page that moved onto a refused host (Workday, iCIMS, UKG or
    // apply.handoff_hosts) since the session opened is not filled: its window is
    // closed and the answer is the same refusal the session open and the drive
    // give. Checked here, after the CV lookup and right before the first write,
    // so nothing awaited in between can move the page past it.
    const refused = await refusedDestination(sessionId);
    if (refused) return Response.json(unsupportedSessionJson(refused, application, true));
    const result = await fillSession(sessionId, safeAnswers, fields, cvPath, cvUploadName, undefined, material?{root:careerOpsRoot(),jobId:material.jobId,token:body.documentToken!}:undefined);
    const cvAttached=material?result.steps.some(step=>step.ok&&/CV attached/.test(step.label)):!!cvPath;
    const unmetLabels = (result.issues ?? []).flatMap((issue) =>
      issue.code === "required-empty" && Array.isArray(issue.labels) ? issue.labels : [],
    );
    const decision = handoffDecision({
      fields,
      answers: safeAnswers,
      cvAttached,
      steps: result.steps,
      unmetLabels,
    });
    const issues = [...(result.issues ?? [])];
    for (const gap of decision.gaps) {
      if (!issues.some((issue) => issue.message === gap.message)) issues.push(gap as ApplyIssue);
    }
    const handedOff = !!handoff && decision.handoff;
    if (handedOff) await handoffSession(sessionId).catch(() => {});
    return Response.json({ ...result, issues, handedOff, cvAttached });
  } catch (e) {
    return Response.json({ error: e instanceof Error ? e.message.slice(0, 200) : "fill failed" }, { status: 500 });
  }
}
