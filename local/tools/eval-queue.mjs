#!/usr/bin/env node
import {workplacePreferences,classifyWorkplace,assessWorkplace} from './workplace.mjs';
/**
 * eval-queue.mjs: automatic evaluation of discovered jobs.
 *
 *   node local/tools/eval-queue.mjs            # screen, then evaluate (within budget)
 *   node local/tools/eval-queue.mjs --screen-only
 *   node local/tools/eval-queue.mjs --dry-run  # print the plan, change nothing
 *
 * Order of work (cheap and deterministic first; AI last):
 *   1. Screen every Discovered job with zero-token checks: title relevance
 *      (portals.yml title_filter), remote-from-Maryland location label,
 *      required years above the stretch band, duplicates (same company + title),
 *      and liveness (check-liveness.mjs, public ATS APIs; expired → flagged).
 *   2. Rank the survivors: posted within 72 h first, then early-career titles,
 *      then newest.
 *   3. Evaluate each through the local dashboard's audited worker (POST /api/run,
 *      your Claude subscription; no API key, no blanket permission flags).
 *      Checks the plan-usage guard (pause at 80%) before every evaluation and
 *      stops at the daily budget (modes/_custom.md: 25 full evaluations/day).
 *   4. Score ≥ 4.0 and not hard-excluded on remote → tailored résumé (PDF +
 *      DOCX) and a cover-letter draft built from the evaluation. Nothing is
 *      ever submitted or sent.
 * State for the app's Automation page: local/app/automation.json.
 */
import { readFileSync, writeFileSync, renameSync, mkdirSync, existsSync, rmSync, appendFileSync, statSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import * as yaml from 'js-yaml';
import { buildAppData } from './app-data.mjs';
import {cycleBoundary} from './cycle-runtime.mjs';
import { settings, readJSON, startWorkflow } from './operation.mjs';
import { checkProvider } from './provider-runtime.mjs';
import { runContentTask } from './content-tasks.mjs';
import {verifiedProfile} from './verified-profile.mjs';
import { canRecommend, internshipTarget, remoteEvidence, internshipEligibility } from './opportunity-intelligence.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const STATE = join(ROOT, 'local/app/automation.json');
const LOCK = join(ROOT, 'local/logs/.eval.lock');
const ACTIVITY = join(ROOT, 'local/app/activity.jsonl');
const BASE = process.env.CAREER_OPS_WEB || 'http://127.0.0.1:3000';
const DAILY_BUDGET = Number(process.env.CAREER_OPS_EVAL_BUDGET || 25);
const USAGE_MAX = 80;
const args = process.argv.slice(2);
const DRY = args.includes('--dry-run');
const SCREEN_ONLY = args.includes('--screen-only');

const today = () => new Date().toLocaleDateString('en-CA');
export function readState() {
  try { return JSON.parse(readFileSync(STATE, 'utf8')); } catch { return {}; }
}
function save(st) {
  if (DRY) return;
  mkdirSync(dirname(STATE), { recursive: true });
  writeFileSync(STATE + '.tmp', JSON.stringify(st, null, 2));
  renameSync(STATE + '.tmp', STATE);
}
const log = (text) => { if (!DRY) appendFileSync(ACTIVITY, JSON.stringify({ at: new Date().toISOString(), text }) + '\n'); };
const notify = (title, msg) => { if (DRY) return; try { execFileSync('/usr/bin/osascript', ['-e', `display notification ${JSON.stringify(msg)} with title ${JSON.stringify(title)}`]); } catch { /* best effort */ } };
function error(st, source, message) {
  st.errors = [{ at: new Date().toISOString(), source, message: String(message).slice(0, 300) }, ...(st.errors || [])].slice(0, 30);
}

// ── deterministic screening ────────────────────────────────────────────────
const EARLY = /\b(intern(ship)?|new grad|graduate|entry|junior|associate|early career|apprentice|fellow(ship)?|rotational|university|analyst i|scientist i|engineer i)\b/i;

/** Minimum years a posting requires, from the scanner's "yrs:" note. Preferred years don't count. */
export function requiredYears(note) {
  const t = String(note || '').toLowerCase();
  if (!t || /none stated|unread/.test(t) || /^pref/.test(t.replace(/^experience:\s*/, ''))) return null;
  const m = t.match(/(\d+)\s*(\+|-|–|\/)/) || t.match(/(\d+)/);
  return m ? Number(m[1]) : null;
}

export function screenJob(job, { titleOk, maxYears = 3, seen = new Map() }) {
  if (!titleOk(job.title) && !internshipTarget(job)) return 'off-target title (recruiting, sales, admin, senior or unrelated)';
  if (job.workplaceAssessment?job.workplaceAssessment.blocked:['excluded', 'not-remote'].includes(job.remote?.verdict)) return job.workplaceAssessment?'workplace arrangement or geography excluded by preferences':'not 100% remote';
  const yrs = requiredYears(job.notes);
  if (yrs != null && yrs > maxYears) return `requires ${yrs}+ years (your band: up to ${maxYears})`;
  const key = `${String(job.company).toLowerCase().replace(/[^a-z0-9]/g, '')}|${String(job.title).toLowerCase().replace(/[^a-z0-9]/g, '')}`;
  if (seen.has(key)) return `duplicate of ${seen.get(key)}`;
  seen.set(key, job.url);
  return null;
}

export function rank(jobs, now = Date.now()) {
  const age = (j) => { const d = Date.parse(j.posted || ''); return Number.isFinite(d) ? (now - d) / 3600000 : 1e9; };
  return [...jobs].sort((a, b) => {
    const fa = age(a) <= 72 ? 0 : 1, fb = age(b) <= 72 ? 0 : 1;
    if (fa !== fb) return fa - fb;
    const ia = /intern|student|co-op/i.test(a.title) ? 0 : 1, ib = /intern|student|co-op/i.test(b.title) ? 0 : 1;
    if (ia !== ib) return ia - ib;
    const ea = EARLY.test(a.title) ? 0 : 1, eb = EARLY.test(b.title) ? 0 : 1;
    if (ea !== eb) return ea - eb;
    return age(a) - age(b);
  });
}

function liveness(url) {
  try {
    const out = execFileSync(process.execPath, [join(ROOT, 'check-liveness.mjs'), '--no-fallback', url], { cwd: ROOT, encoding: 'utf8', timeout: 60000, stdio: ['ignore', 'pipe', 'pipe'] });
    if (/❌\s*expired/.test(out)) return 'expired';
    if (/✅\s*active/.test(out)) return 'active';
    return 'uncertain';
  } catch (e) {
    const out = String(e.stdout || '');
    return /❌\s*expired/.test(out) ? 'expired' : 'uncertain';
  }
}

async function usageCheck() { const p=await checkProvider(settings().provider||'claude'); return {ok:p.available,message:p.reason}; }
async function runWorker(body,onEvent) {
  const data=buildAppData();
  const job=data.jobs.find(j=>body.kind==='evaluate'?j.url===body.input:String(Number(j.reportNum))===String(Number(body.input)));
  if(!job)return {status:'error',message:'Job changed; refresh before resuming'};
  return runContentTask(body.kind==='evaluate'?'evaluate':'materials',job,{onProgress:onEvent});
}

/** Cover-letter brief built only from the evaluation report (no new claims; the worker writes from cv.md). */
export function coverBrief(job) {
  const r = job.report || {};
  const strengths = (r.strengths || []).slice(0, 3).join('; ');
  return {
    why: `The ${job.title} role at ${job.company} matches my target path (${r.archetype || 'data/analytics'}). ${r.verdict || ''}`.slice(0, 950),
    problem: `What the posting asks this role to deliver, per the evaluation: ${r.verdict || job.title}`.slice(0, 950),
    approach: `Lead with the evidence the evaluation found in my CV: ${strengths || 'my most relevant projects'}.`.slice(0, 950),
    tone: 'formal',
  };
}

async function prepareMaterials(st, job) {
  if(settings().bulkDocumentsPaused!==false){st.queue.pausedReason="Bulk document generation is paused for candidate review of the corrected master-based samples.";save(st);return;}
  cycleBoundary();const u=await usageCheck();
  if(!u.ok){st.queue.pausedReason=u.message+'; unfinished materials retained. Select another available provider in Automation.';save(st);return;}
  st.current={id:job.id,company:job.company,title:job.title,step:'Preparing documents',startedAt:new Date().toISOString()};save(st);
  const result=await runContentTask('materials',job,{onProgress:e=>{st.current.step=e.msg;save(st);}});
  if(result.status==='paused'){st.queue.pausedReason=result.message;save(st);return;}
  if(result.status!=='done'){error(st,'Documents '+job.company,result.message);save(st);return;}
  log(`Materials prepared: ${job.company} · ${job.title} (review before applying)`);
}

// ── main ───────────────────────────────────────────────────────────────────
async function main() {
  if(!process.env.APPLYSPACE_RUN_ID && !DRY && !SCREEN_ONLY){
    const manual=args.includes('--manual') || process.env.CAREER_OPS_MANUAL==='1';
    console.log(startWorkflow(args.includes('--job')?'job:'+args[args.indexOf('--job')+1]:'All Opportunities',true,{trigger:manual?'manual':'scheduled'}));return;
  }
  if (!DRY && !SCREEN_ONLY && !args.includes('--manual') && process.env.CAREER_OPS_MANUAL !== '1' && settings().mode !== 'scheduled') { console.log('eval-queue: On Demand; no scheduled evaluations'); return; }

  if (!DRY) {
    mkdirSync(dirname(LOCK), { recursive: true });
    if (existsSync(LOCK)) {
      let owner = 0; try { owner = Number(readFileSync(join(LOCK, 'pid'), 'utf8')); } catch {}
      let active = false; try { if(owner > 0) { process.kill(owner, 0); active = true; } } catch {}
      if (!active && Date.now() - statSync(LOCK).mtimeMs > 60000) rmSync(LOCK, { recursive: true });
    }
    try { mkdirSync(LOCK); writeFileSync(join(LOCK, 'pid'), String(process.pid)); } catch { console.log('eval-queue: another run is active'); return; }
  }
  const st = readState();
  st.screened ||= {}; st.liveness ||= {}; st.errors ||= [];
  if (st.budget?.date !== today()) st.budget = { date: today(), used: 0, limit: DAILY_BUDGET };
  st.budget.limit = DAILY_BUDGET;
  st.queue = { running: true, startedAt: new Date().toISOString(), done: 0, total: 0, screened: 0, expired: 0 };
  st.current = null;
  save(st);
  try {
    const portals = yaml.load(readFileSync(join(ROOT, 'portals.yml'), 'utf8'));
    const { buildTitleFilter } = await import(join(ROOT, 'scan.mjs'));
    const titleOk = buildTitleFilter(portals.title_filter);
    const profile = yaml.load(readFileSync(join(ROOT, 'config/profile.yml'), 'utf8')) || {};
    const maxYears = Number(profile?.candidate?.years_of_experience ?? profile?.years_of_experience ?? 1) + Number(portals?.experience_filter?.stretch_years ?? 2);

    let data = buildAppData();
    const seen = new Map();
    for (const j of data.jobs.filter((x) => x.isTracked || x.trackerNum != null)) seen.set(`${String(j.company).toLowerCase().replace(/[^a-z0-9]/g, '')}|${String(j.title).toLowerCase().replace(/[^a-z0-9]/g, '')}`, `tracker #${j.trackerNum}`);
    const selected = args.includes('--job') ? args[args.indexOf('--job') + 1] : null;
    const pending = data.jobs.filter((j) => (!selected || j.id === selected) && (!args.includes('--internships') || ['Internship', 'Graduate program'].includes(j.category)) && ['pipeline', 'internship-feed'].includes(j.source) && j.status === 'Discovered' && !j.withdrawn && !j.archived && (!st.screened[j.url] || selected || (st.screened[j.url]?.retry && Date.now() - Date.parse(st.screened[j.url].at) > 6 * 3600000)) && st.liveness[j.url]?.state !== 'expired');
    const candidates = [];
    for (const j of pending) {
      if (existsSync(join(ROOT, 'local/app/workflow.cancel')) || existsSync(join(ROOT, 'local/app/automation.pause'))) break;
      const why = screenJob(j, { titleOk, maxYears, seen });
      if (why) { st.screened[j.url] = { reason: why, at: new Date().toISOString(), company: j.company, title: j.title }; st.queue.screened++; continue; }
      candidates.push(j);
    }
    // Liveness on survivors (API first; a non-API page stays "uncertain", never "expired").
    const live = [];
    for (const j of candidates) {
      cycleBoundary();
      if (existsSync(join(ROOT, 'local/app/workflow.cancel')) || existsSync(join(ROOT, 'local/app/automation.pause'))) break;
      const prev = st.liveness[j.url];
      const fresh = prev && Date.now() - Date.parse(prev.at) < 12 * 3600000;
      const state = fresh ? prev.state : (DRY ? 'unchecked' : liveness(j.url));
      st.liveness[j.url] = { state, at: fresh ? prev.at : new Date().toISOString() };
      if (state === 'expired') { st.queue.expired++; log(`Expired posting flagged: ${j.company} · ${j.title}`); continue; }
      if (state !== 'active' && !DRY) { st.screened[j.url] = { reason: 'Active posting unverified; review employer source', retry: true, at: new Date().toISOString() }; continue; }
      live.push(j);
    }
    const order = rank(live);
    st.queue.total = order.length;
    save(st);
    if (DRY || SCREEN_ONLY) {
      console.log(JSON.stringify({ screened: Object.values(st.screened).length, expired: st.queue.expired, toEvaluate: order.map((j) => `${j.company} · ${j.title} · ${j.posted || ''}`) }, null, 2));
      return;
    }
    const unfinished = data.jobs.filter(j => j.score >= 4 && canRecommend(j) && j.reportNum && (!j.materials.some(m => m.kind === 'Résumé' && m.name.endsWith('.pdf')) || !j.materials.some(m => m.kind === 'Cover letter')));
    if (!order.length && !unfinished.length) { console.log('eval-queue: nothing to evaluate'); return; }


    for (const j of unfinished) { await prepareMaterials(st, j); if (st.queue.pausedReason) return; }
    let strong = 0;
    for (const job of order) {
      cycleBoundary();
      if (st.budget.used >= st.budget.limit) { st.queue.pausedReason = `Daily budget reached (${st.budget.limit} evaluations). Resumes tomorrow.`; break; }
      if (existsSync(join(ROOT, 'local/app/workflow.cancel'))) { st.queue.pausedReason = 'Cancelled by you; unfinished records preserved.'; break; }
      let jd = readJSON('local/app/opportunities.json', []).find(j => j.url === job.url)?.description || '';
      if (!jd) {
        try { jd = execFileSync(process.execPath, [join(ROOT, 'fetch-jd.mjs'), job.url], { cwd: ROOT, encoding: 'utf8', timeout: 45000 }); } catch { jd = ''; }
      }
      if (!jd) { st.screened[job.url] = { reason: 'Full posting unavailable; review required', retry: true, at: new Date().toISOString() }; continue; }
      const raw = join(ROOT, 'local/jd-cache', `${job.id}-raw.txt`), clean = join(ROOT, 'local/jd-cache', `${job.id}-clean.txt`);
      mkdirSync(dirname(raw), { recursive: true }); writeFileSync(raw, jd);
      execFileSync(process.execPath, [join(ROOT, 'posting-guard.mjs'), '--in', raw, '--out', clean], { cwd: ROOT, stdio: 'ignore' });
      const text = readFileSync(clean, 'utf8');
      const remote = remoteEvidence(job.location, job.title, text);
      const eligibility = internshipEligibility(text);
      const assessment=assessWorkplace({...job,description:text},workplacePreferences(verifiedProfile(ROOT)));
      if (assessment.blocked || assessment.state!=='verified' || (job.category === 'Internship' && ['Degree conflict', 'Graduation conflict', 'Return-to-school review'].includes(eligibility.verdict))) {
        st.screened[job.url] = { reason: `${remote.text}; ${eligibility.verdict}`, at: new Date().toISOString() }; continue;
      }
      const u = await usageCheck();
      if (!u.ok) { st.queue.pausedReason = `Provider paused evaluation: ${u.message || ''}. Select an available provider in Automation`.trim(); break; }
      if (existsSync(join(ROOT, 'local/app/automation.pause'))) { st.queue.pausedReason = 'Paused by you.'; break; }
      st.current = { id: job.id, company: job.company, title: job.title, step: 'Evaluating', startedAt: new Date().toISOString() };
      save(st);
      const r = await runWorker({ kind: 'evaluate', input: job.url }, (ev) => {
        const m = ev.msg || ev.status || '';
        if ((ev.type === 'status' || ev.type === 'tool') && m) { st.current.step = String(m).slice(0, 90); save(st); }
      });
      if(r.status!=='paused') st.budget.used++;
      if(r.status==='paused'){st.queue.pausedReason=r.message;save(st);break;}
      st.queue.done++;
      if (r.status !== 'done') {
        error(st, `${job.company} · ${job.title}`, r.status === 'gated' ? `Stopped for your confirmation: ${r.message}` : r.message);
        st.screened[job.url] = { reason: r.status === 'gated' ? `needs your review: ${r.message}` : `evaluation failed: ${r.message}`, at: new Date().toISOString(), company: job.company, title: job.title, retry: r.status !== 'gated' };
        save(st);
        continue;
      }
      log(`Evaluated: ${job.company} · ${job.title}`);
      data = buildAppData();
      const ev = data.jobs.find((x) => x.url === job.url && x.trackerNum != null);
      if (ev && ev.score != null && ev.score >= 4.0 && canRecommend(ev)) {
        strong++;
        notify('ApplySpace: strong match', `${ev.company}: ${ev.title} scored ${ev.score}/5. Preparing materials for your review.`);
        await prepareMaterials(st, ev);
      }
      st.current = null;
      save(st);
    }
    if (strong) log(`${strong} strong match(es) ready for review`);
  } catch (e) {
    if(e.controlled||e.paused)st.queue.pausedReason=e.message;else error(st, 'eval-queue', e.stack || e.message);
  } finally {
    st.queue.running = false;
    st.queue.finishedAt = new Date().toISOString();
    st.current = null;
    st.lastRunAt = st.queue.finishedAt;
    // Failed (not gated) evaluations get one retry on the next run.
    for (const [u, s] of Object.entries(st.screened)) if (s.retry && Date.now() - Date.parse(s.at) > 6 * 3600000) delete st.screened[u];
    save(st);
    if (!DRY) { try { rmSync(LOCK, { recursive: true }); } catch { /* already gone */ } }
    try { execFileSync(process.execPath, [join(ROOT, 'local/tools/app-action.mjs'), 'refresh'], { cwd: ROOT, stdio: 'ignore' }); } catch { /* best effort */ }
  }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) await main();
