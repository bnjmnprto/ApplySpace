#!/usr/bin/env node
import {candidateFromProfile,analyzeCandidate} from './candidate-match.mjs';
import {classifyWorkplace,assessWorkplace} from './workplace.mjs';
import {verifiedProfile} from './verified-profile.mjs';
import { workflowIntelligence } from './workflow-intelligence.mjs';
import { companyCacheKey } from '../../web/src/lib/core/logo-cache-key.mjs';
import { withActionPriorities } from './action-priority.mjs';
import { buildAdvanced } from './advanced-intelligence.mjs';
import { qualitySnapshot } from './quality-auditor.mjs';
import { integrityItems } from './reliability.mjs';
import { buildApplicationCenter } from './application-center.mjs';
/**
 * app-data.mjs: build the Career Ops desktop app's data file from existing
 * career-ops data. Read-only on every career-ops file; writes only
 * local/app/data.json (atomically). Zero tokens, no network.
 *
 *   node local/tools/app-data.mjs            # print JSON
 *   node local/tools/app-data.mjs --write    # write local/app/data.json
 *
 * Sources: data/pipeline.md (discovered), data/applications.md (tracker),
 * reports/*.md (scores, AI explanation), data/scan-history.tsv (discovery
 * dates), data/scan-runs.tsv (searches), portals.yml notes (industry),
 * output/ (materials), followup-cadence.mjs (follow-ups),
 * local/mail-watch/* (email), local/app/state.json (approve/archive marks).
 */
import { readFileSync, writeFileSync, existsSync, mkdirSync, renameSync, readdirSync, statSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join, dirname, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import * as yaml from 'js-yaml';
import { parseTracker } from './monitor-snapshot.mjs';
import { listTree } from '../../lib/walk-tree.mjs';
import { employmentCategory, internshipEligibility, remoteEvidence, compensationEvidence, canRecommend } from './opportunity-intelligence.mjs';
import { buildAnalytics,documentsReady } from './application-analytics.mjs';
import { documentSnapshot, uploadPlans, synchronizeEditedDocuments } from './document-packages.mjs';
import {refreshControlStatus} from './search-controller.mjs';
import { settings, workflow } from './operation.mjs';
import { locationEligibility as locationOnly } from './location-eligibility.mjs';

/** Location label plus the title: "Data Analyst - Remote" at "Eden Prairie, MN" is a remote role tied to a state. */
export function locationEligibility(location, title = '') {
  const r = locationOnly(location);
  const t = String(title || '');
  if (r.verdict === 'not-remote' && /\b(remote|work from home|telecommute)\b/i.test(t) && !/\b(hybrid|on-?site|in[- ]office)\b/i.test(t)) {
    const again = locationOnly(`${location || ''} · Remote`);
    return again.verdict === 'likely' ? again : { verdict: 'restricted', text: `Title says remote; location names ${location}: confirm Maryland is eligible` };
  }
  return r;
}

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const read = (p) => { try { return readFileSync(join(ROOT, p), 'utf8'); } catch { return ''; } };
const json = (p, d) => { try { return JSON.parse(read(p) || 'null') ?? d; } catch { return d; } };
const idOf = (url) => createHash('sha1').update(String(url)).digest('hex').slice(0, 12);
const norm = (s) => String(s || '').toLowerCase().replace(/[,®.]/g, '').replace(/\b(incorporated|inc|corporation|corp|llc|ltd|limited)\b/g, '').replace(/[^a-z0-9]+/g, ' ').trim();
const slug = (s) => norm(s).replace(/ /g, '-');

const SECTORS = { biotech: 'Biotech', consulting: 'Consulting', finance: 'Finance & Banking', govcon: 'Government Contracting', healthcare: 'Healthcare', insurance: 'Insurance', remote: 'Remote-first', research: 'Research', tech: 'Technology & AI', ai: 'Technology & AI', fintech: 'Finance & Banking', 'technology & ai': 'Technology & AI', 'education technology': 'Education Technology', energy: 'Energy' };
const POST_APPLY = ['Applied', 'Responded', 'Assessment', 'Interview', 'Offer', 'Hired', 'Rejected'];

export function parsePipeline(md) {
  const out = [];
  let section = '';
  for (const line of md.split('\n')) {
    const h = line.match(/^##\s+(.*)/);
    if (h) { section = h[1].trim(); continue; }
    const m = line.match(/^- \[( |x|X|!)\]\s+(\S+)(.*)$/);
    if (!m) continue;
    const cells = m[3].split(' | ').map((s) => s.trim()).filter((s, i) => i > 0 || s);
    const [company = '', title = '', location = '', ...rest] = m[3].replace(/^\s*\|\s*/, '').split(' | ').map((s) => s.trim());
    const posted = (rest.find((r) => r.startsWith('posted:')) || '').replace('posted:', '').trim() || null;
    const yrs = (rest.find((r) => r.startsWith('yrs:')) || '').replace('yrs:', '').trim() || null;
    const salary = rest.find((r) => /\d{2,3}[,.]?\d{3}|\$|USD|\/h(ou)?r/i.test(r) && !r.startsWith('posted:')) || null;
    void cells;
    out.push({ url: m[2], done: m[1] !== ' ', flag: m[1] === '!', section, company, title, location, posted, yrs, salary });
  }
  return out;
}

export function parseSalary(text) {
  if (!text || /per month|monthly|CAD|EUR|GBP/i.test(text)) return { min: null, max: null };
  const t = String(text).replace(/,/g, '');
  const hourly = /\/\s*h(ou)?r|hourly|per hour/i.test(t);
  const nums = [...t.matchAll(/\$?\s*(\d+(?:\.\d+)?)\s*(k|K)?/g)].map((m) => Number(m[1]) * (m[2] ? 1000 : 1)).filter((n) => n >= 10);
  if (!nums.length) return { min: null, max: null };
  const scale = (n) => (hourly || n < 200 ? n * 2080 : n);
  const vals = nums.map(scale).filter((n) => n >= 15000 && n <= 2000000);
  if (!vals.length) return { min: null, max: null };
  return { min: Math.min(...vals), max: Math.max(...vals) };
}

function industries() {
  const map = new Map();
  try {
    const doc = yaml.load(read('portals.yml')) || {};
    for (const c of doc.tracked_companies || []) {
      const n = String(c.notes || '');
      const m = n.match(/^([a-z][a-z &/-]{1,30});/i);
      if (m && SECTORS[m[1].trim().toLowerCase()]) map.set(norm(c.name), SECTORS[m[1].trim().toLowerCase()]);
    }
  } catch { /* industry is optional */ }
  return map;
}

function firstSeen() {
  const map = new Map();
  const byDay = new Map();
  const lines = read('data/scan-history.tsv').split('\n');
  const h = (lines[0] || '').split('\t');
  const iu = h.indexOf('url'), id = h.indexOf('first_seen'), is = h.indexOf('status'), ip = h.indexOf('posted_at');
  for (const l of lines.slice(1)) {
    const c = l.split('\t');
    if (!c[iu]) continue;
    map.set(c[iu], { first: c[id], posted: c[ip] || null, status: c[is], employmentType: c[h.indexOf('employment_type')] || null, deadline: c[h.indexOf('closes_at')] || null });
    if (c[is] === 'added') byDay.set(c[id], (byDay.get(c[id]) || 0) + 1);
  }
  return { map, byDay };
}

function reportInfo(link) {
  const m = String(link || '').match(/\(([^)]+\.md)\)/) || String(link || '').match(/(reports\/[^\s|]+\.md)/);
  if (!m) return null;
  const rel = m[1].replace(/^\.\.\//, '');
  const text = read(rel);
  if (!text) return null;
  const header = (k) => (text.match(new RegExp(`^\\*\\*${k}:\\*\\*\\s*(.+)$`, 'm')) || [])[1]?.trim() ?? null;
  const ms = text.match(/## Machine Summary\s+```yaml\n([\s\S]*?)```/);
  let summary = {};
  try { summary = ms ? yaml.load(ms[1]) || {} : {}; } catch { summary = {}; }
  const s100 = text.match(/Suitability Score \(100-pt\)[\s\S]*?\*\*(?:Total|TOTAL)[^0-9]*(\d{1,3})\s*\/\s*100/) || text.match(/(\d{1,3})\s*\/\s*100/);
  return {
    path: rel,
    jd: text.split('## Job Description (archived verbatim)')[1] || '',
    url: header('URL'),
    decision: header('Decision'),
    remoteNote: header('Remote eligibility'),
    legitimacy: header('Legitimacy'),
    archetype: header('Archetype'),
    score100: s100 ? Number(s100[1]) : null,
    verdict: (text.match(/## Verdict[^\n]*\n+([^\n]+)/) || [])[1]?.trim() ?? null,
    strengths: summary.top_strengths || [],
    gaps: [...(summary.hard_stops || []), ...(summary.soft_gaps || [])],
    nextAction: summary.next_action || null,
    comp: summary.advertised_comp || null,
    location: summary.posting_location || null,
  };
}

function materials(company, reportNum) {
  const found = [];
  const outDir = join(ROOT, 'output');
  if (!existsSync(outDir)) return found;
  for (const p of listTree(outDir, { match: /\.(pdf|docx|md|html)$/i })) {
    const n = p.split('/').pop().toLowerCase();
    const hit = !/\.overflow\.pdf$/.test(p) && reportNum && new RegExp(`(^|[^0-9])0*${Number(reportNum)}([^0-9]|$)`).test(n) && /cv|resume|cover/.test(n);
    if (hit) found.push({ name: p.split('/').pop(), path: p, kind: /cover/.test(n) ? 'Cover letter' : /cv|resume/.test(n) ? 'Résumé' : 'Document', mtime: statSync(p).mtimeMs });
  }
  return found.sort((a, b) => b.mtime - a.mtime).map(({ mtime, ...r }) => r);
}

export const dueFollowups = (entries) => entries.filter(e => ['overdue', 'urgent', 'due'].includes(String(e.urgency || '').toLowerCase()));
function followupsPending() {
  try {
    const out = JSON.parse(execFileSync(process.execPath, [join(ROOT, 'followup-cadence.mjs'), '--json'], { cwd: ROOT, encoding: 'utf8', timeout: 20000 }));
    const entries = dueFollowups(out.entries || []);
    return { count: entries.length, entries };
  } catch { return { count: 0, entries: [] }; }
}

const SEARCH_HOURS = [6, 9, 12, 15, 18, 21];
const EVAL_HOURS = Array.from({ length: 16 }, (_, i) => i + 7);
export function nextRun(hours, minute, from = new Date()) {
  for (let d = 0; d < 2; d++) for (const h of hours) {
    const t = new Date(from); t.setDate(t.getDate() + d); t.setHours(h, minute, 0, 0);
    if (t > from) return t.toISOString();
  }
  return null;
}
function agent(label) {
  try {
    const out = execFileSync('/bin/launchctl', ['print', `gui/${process.getuid()}/${label}`], { encoding: 'utf8', timeout: 5000, stdio: ['ignore', 'pipe', 'ignore'] });
    const get = (k) => (out.match(new RegExp(`\\n\\s*${k} = ([^\\n]+)`)) || [])[1]?.trim() ?? null;
    return { loaded: true, state: get('state'), runs: Number(get('runs') || 0), lastExit: get('last exit code') };
  } catch { return { loaded: false }; }
}
function automationInfo(auto) {
  const runs = read('data/scan-runs.tsv').split('\n').filter(Boolean);
  const h = (runs[0] || '').split('\t');
  const last = runs.length > 1 ? runs[runs.length - 1].split('\t') : null;
  const col = (n) => (last ? last[h.indexOf(n)] : null);
  let portals = {};
  try { portals = yaml.load(read('portals.yml')) || {}; } catch { /* counts only */ }
  const employers = (portals.tracked_companies || []).filter((c) => c.enabled !== false).length;
  const pendingEmployers = (portals.tracked_companies || []).filter((c) => c.enabled === false && /verification pending/.test(c.notes || '')).length;
  const boards = (portals.job_boards || []).filter((b) => b.enabled !== false).map((b) => b.name);
  const errors = [...(auto.errors || [])];
  const scanErr = Number(col('errors') || 0);
  if (scanErr) errors.unshift({ at: col('timestamp'), source: 'search', message: `${scanErr} job source(s) did not answer in the last search (mostly Workday rate limits; retried next run).` });
  const agents = { search: agent('local.careerops.daily'), evaluation: agent('local.careerops.eval'), email: agent('local.careerops.mail'), dashboard: agent('io.career-ops.web'), monitor: agent('local.careerops.monitor') };
  for (const [k, a] of Object.entries(agents)) if (a.lastExit && !/^(0|\(never exited\))$/.test(a.lastExit)) errors.push({ at: null, source: k, message: `Last run exited with code ${a.lastExit}.` });
  const mode = settings().mode;
  return {
    mode, usage: json('local/app/usage.json', null), workflow: workflow(), control:workflow().control, agents,
    search: {
      running: workflow().control.status === 'Searching',
      last: col('timestamp'), lastFound: Number(col('found') || 0), lastNew: Number(col('new_added') || 0),
      next: mode === 'scheduled' ? nextRun(SEARCH_HOURS, 0) : null, schedule: mode === 'scheduled' ? 'Every 3 hours, 6 AM–9 PM' : mode === 'on-launch' ? 'When opened' : 'On Demand',
    },
    evaluation: {
      running: workflow().control.status === 'Evaluating', paused: workflow().control.status === 'Paused',
      current: auto.current || null, done: auto.queue?.done ?? 0, total: auto.queue?.total ?? 0,
      pausedReason: auto.queue?.pausedReason || null, lastRun: auto.lastRunAt || null,
      budgetUsed: auto.budget?.date === new Date().toLocaleDateString('en-CA') ? auto.budget.used : 0, budgetLimit: auto.budget?.limit ?? 25,
      next: mode === 'scheduled' ? nextRun(EVAL_HOURS, 40) : null, schedule: mode === 'scheduled' ? 'After search, and hourly 7:40 AM–10:40 PM' : 'Only within a requested workflow',
    },
    sources: { employers, pendingEmployers, boards, lastScanned: Number(col('companies') || 0) },
    errors: [...errors, ...(json('local/app/internship-search.json', {}).errors || []).map(e => ({ source: e.company, message: e.message }))].slice(0, 25),
  };
}

export function buildAppData() {
  const savedOpportunities=json('local/app/opportunities.json', []);
  const opportunityByURL=new Map(savedOpportunities.map(p=>[p.url,p]));
  const ind = industries();
  const { map: seen, byDay } = firstSeen();
  const state = json('local/app/state.json', { approved: {}, archived: {} });
  const tracker = parseTracker(read('data/applications.md'));
  const trackerLines = read('data/applications.md').split('\n').filter((l) => /^\|\s*\d+\s*\|/.test(l));
  const pipeline = parsePipeline(read('data/pipeline.md'));
  const jobs = new Map();

  tracker.forEach((r, i) => {
    const cells = trackerLines[i].split('|').slice(1, -1).map((s) => s.trim());
    const rep = reportInfo(cells[7]);
    const url = rep?.url || null;
    const id = url ? idOf(url) : `t${r.num}`;
    const pipe = url ? pipeline.find((p) => p.url === url) : null;
    const loc = rep?.location || pipe?.location || '';
    const sal = rep?.comp || pipe?.salary || null;
    jobs.set(id, {
      id, url, trackerNum: Number(r.num), company: r.company, title: r.role, location: loc,
      salary: sal, ...(() => { const s = parseSalary(sal); return { salaryMin: s.min, salaryMax: s.max }; })(),
      posted: pipe?.posted || seen.get(url)?.posted || null, discovered: seen.get(url)?.first || r.date,
      industry: ind.get(norm(r.company)) || null,
      remote: rep?.remoteNote && /requires|confirm|⚠|unverified/i.test(rep.remoteNote) ? { verdict: 'restricted', text: rep.remoteNote.replace(/[⚠️✅]/g, '').trim() } : remoteEvidence(loc, r.role, rep?.jd || ''),
      score: r.score, score100: rep?.score100 ?? null, status: r.status, notes: cells[8] || '',
      report: rep ? { path: rep.path, decision: rep.decision, verdict: rep.verdict, strengths: rep.strengths, gaps: rep.gaps, nextAction: rep.nextAction, legitimacy: rep.legitimacy, archetype: rep.archetype } : null,
      reportNum: (cells[7].match(/\[(\d+)\]/) || [])[1] || null,
      materials: materials(r.company, (cells[7].match(/\[(\d+)\]/) || [])[1]),
      source: 'tracker',
    });
  });

  for (const p of pipeline) {
    const id = idOf(p.url);
    if (jobs.has(id)) continue;
    if (p.done && !p.flag) continue; // processed or dismissed: the tracker row (if any) represents it
    const s = parseSalary(p.salary);
    jobs.set(id, {
      id, url: p.url, trackerNum: null, company: p.company, title: p.title, location: p.location,
      salary: p.salary, salaryMin: s.min, salaryMax: s.max, posted: p.posted || seen.get(p.url)?.posted || null,
      discovered: seen.get(p.url)?.first || null, industry: ind.get(norm(p.company)) || null,
      remote: locationEligibility(p.location, p.title), score: null, score100: null,
      status: p.flag ? 'Needs JD' : 'Discovered', notes: p.yrs ? `experience: ${p.yrs}` : '', report: null, reportNum: null,
      materials: [], source: 'pipeline',
    });
  }

  for (const p of savedOpportunities) {
    p.eligibility=internshipEligibility(p.description||'');
    p.salary ||= compensationEvidence(p.description||'');
    const id = idOf(p.url);
    if (jobs.has(id)) {
      jobs.get(id).industry ||= SECTORS[String(p.industry || '').toLowerCase()] || (Object.values(SECTORS).includes(p.industry) ? p.industry : null);
      if(!jobs.get(id).salary&&p.salary){const sal=parseSalary(p.salary);Object.assign(jobs.get(id),{salary:p.salary,salaryMin:sal.min,salaryMax:sal.max});}
      Object.assign(jobs.get(id), { category: p.category, eligibility: p.eligibility, remote: remoteEvidence(p.location,p.title,p.description||''), deadline: p.eligibility?.deadline, start: p.eligibility?.start, checkedAt: p.checkedAt, liveness: p.liveness });
      continue;
    }
    const sal = parseSalary(p.salary);
    jobs.set(id, { id, url: p.url, trackerNum: null, company: p.company, title: p.title, location: p.location,
      salary: p.salary, salaryMin: sal.min, salaryMax: sal.max, posted: p.posted, discovered: p.discovered,
      industry: ind.get(norm(p.company)) || SECTORS[String(p.industry || '').toLowerCase()] || (Object.values(SECTORS).includes(p.industry) ? p.industry : null), remote: remoteEvidence(p.location,p.title,p.description||''), category: p.category, eligibility: p.eligibility,
      deadline: p.eligibility?.deadline, start: p.eligibility?.start, checkedAt: p.checkedAt, liveness: p.liveness,
      score: null, score100: null, status: 'Discovered', notes: p.repostOf ? 'Possible repost: ' + p.repostOf : '', report: null, reportNum: null, materials: [], source: 'internship-feed' });
  }

  const auto = json('local/app/automation.json', {});
  const dupKey = (j) => `${norm(j.company)}|${norm(j.title)}`;
  const firstByKey = new Map();
  for (const j of [...jobs.values()].sort((a, b) => (b.trackerNum != null) - (a.trackerNum != null))) {
    const k = dupKey(j);
    if (firstByKey.has(k) && j.source === 'pipeline') { jobs.delete(j.id); continue; } // same company + title already listed
    firstByKey.set(k, j.id);
  }
  const candidate=candidateFromProfile(verifiedProfile(ROOT),readFileSync(join(ROOT,'cv.md'),'utf8'));
  const now = Date.now();
  for (const j of jobs.values()) {
    const description=opportunityByURL.get(j.url)?.description||'';
    const employer={...opportunityByURL.get(j.url),...j,description};j.workplace=classifyWorkplace(employer);j.workplaceAssessment=assessWorkplace(employer,candidate.preferences,j.workplace);j.matchAnalysis=analyzeCandidate(candidate,{...employer,workplace:j.workplace});
    j.experienceRequirement=(description.match(/[^.\n]{0,50}\b(?:\d[–-]?\d?\+? years? (?:of )?(?:professional |relevant |work )?experience|no (?:prior |previous )?experience (?:is )?required)\b[^.\n]{0,100}/i)||[])[0]||j.notes?.match(/experience: (.+)/)?.[1]||null;
    const logoKey=companyCacheKey(j.company);const logoPath=logoKey&&join(ROOT,'.career-ops-web/logo-cache',logoKey+'.png');j.logoPath=logoPath&&existsSync(logoPath)&&statSync(logoPath).size>0?logoPath:null;
    j.category ||= employmentCategory(j.title, seen.get(j.url)?.employmentType);
    j.deadline ||= seen.get(j.url)?.deadline || null;
    j.eligibility ||= null;
    j.approved = Boolean(state.approved?.[j.id]);
    j.archived = Boolean(state.archived?.[j.id]);
    const posted = Date.parse(j.posted || '');
    j.fresh = Number.isFinite(posted) && now - posted <= 72 * 3600000;
    const closes = j.deadline && /^\d{4}-\d{2}-\d{2}$/.test(j.deadline) ? new Date(j.deadline + 'T23:59:59').getTime() : Date.parse(j.deadline || '');
    j.expired = j.liveness === 'expired' || auto.liveness?.[j.url]?.state === 'expired' || (Number.isFinite(closes) && closes < now);
    const scr = ['pipeline', 'internship-feed'].includes(j.source) ? auto.screened?.[j.url] : null;
    j.screenReason = scr && !scr.retry ? scr.reason : null;
    j.evaluating = auto.current?.id === j.id;
    if(j.workplaceAssessment?.blocked)j.screenReason=j.workplaceAssessment.reasons.join(' ');
    if (j.source === 'internship-feed' && ['Degree conflict','Graduation conflict'].includes(j.eligibility?.verdict)) j.screenReason = j.eligibility.verdict;
    j.displayStatus = j.archived ? 'Archived'
      : j.expired && ['Discovered', 'Evaluated'].includes(j.status) ? 'Expired'
      : j.screenReason && j.status === 'Discovered' ? 'Screened out'
      : (j.status === 'Evaluated' && documentsReady(j) ? (j.approved ? 'Prepared' : 'Awaiting Review') : j.status === 'Evaluated' && j.score >= 4 && canRecommend(j) ? 'Qualified' : j.approved && ['Discovered', 'Evaluated'].includes(j.status) ? 'Approved' : j.status);
  }
  const documents=documentSnapshot();
  const documentUploads=uploadPlans();
  for(const j of jobs.values()){
    const docs=documents.filter(d=>d.jobId===j.id);
    if(docs.length){
      j.documentDrafts=docs.length; j.documentsApproved=['resume','cover'].every(kind=>docs.some(d=>d.kind===kind&&d.approved));
      j.materials=docs.flatMap(d=>[d.pdf,d.docx].map(path=>({name:path.split('/').pop(),path,kind:d.kind==='resume'?'Résumé':'Cover letter'})));
      if(['Discovered','Evaluated'].includes(j.status))j.displayStatus=j.documentsApproved?'Prepared':'Awaiting Review';
    }
  }
  const list = [...jobs.values()];
  const active = list.filter((j) => !j.archived);
  const count = (f) => active.filter(f).length;
  const fu = followupsPending();
  for (const j of list) j.followupDue = fu.entries.some(e => String(e.num) === String(j.trackerNum));
  const center=buildApplicationCenter(ROOT,list,documents,documentUploads,savedOpportunities);
  for(const j of list)if(center.entries.find(e=>e.jobId===j.id)?.followupReminderDue)j.followupDue=true;
  const intelligenceWorkflow=workflowIntelligence(list,center,documents);
  const populationCount=id=>intelligenceWorkflow.populations[id]?.count||0;
  const discoveredTotal = [...seen.values()].filter((v) => v.status === 'added').length;

  const statusCounts = {};
  for (const j of active) statusCounts[j.displayStatus] = (statusCounts[j.displayStatus] || 0) + 1;
  const industryCounts = {};
  for (const j of active) { const k = j.industry || 'Other / unlabeled'; industryCounts[k] = (industryCounts[k] || 0) + 1; }
  byDay.clear();
  for (const j of list) { const stamp = String(j.discovered || ''); const day = stamp.includes('T') ? new Date(stamp).toLocaleDateString('en-CA', { timeZone: 'America/New_York' }) : stamp.slice(0,10); if (day) byDay.set(day, (byDay.get(day) || 0) + 1); }
  const days = [];
  for (let i = 89; i >= 0; i--) { const d = new Date(Date.now() - i * 86400000).toLocaleDateString('en-CA', { timeZone: 'America/New_York' }); days.push({ date: d, count: byDay.get(d) || 0 }); }
  const bins = [1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5].map((lo) => ({ label: `${lo.toFixed(1)}`, count: active.filter((j) => j.score != null && j.score >= lo && (lo === 4.5 ? j.score <= 5 : j.score < lo + 0.5)).length }));

  const activity = [];
  const sr = read('data/scan-runs.tsv').split('\n'); const sh = (sr[0] || '').split('\t');
  for (const l of sr.slice(1)) { const c = l.split('\t'); if (!c[0]) continue; activity.push({ at: c[0], kind: 'search', text: `Search read ${Number(c[sh.indexOf('found')] || 0).toLocaleString('en-US')} postings, ${c[sh.indexOf('new_added')] || 0} new` }); }
  for (const r of tracker) activity.push({ at: `${r.date}T12:00:00`, kind: 'tracker', text: `${r.company}: ${r.role} · ${r.status}${r.score != null ? ` · ${r.score}/5` : ''}` });
  for (const l of read('local/app/activity.jsonl').split('\n')) { try { const e = JSON.parse(l); activity.push({ at: e.at, kind: 'action', text: e.text }); } catch { /* skip */ } }
  for (const e of json('local/mail-watch/events.json', [])) activity.push({ at: e.date ? new Date(e.date).toISOString() : '', kind: 'email', text: `Email · ${e.type}: ${e.company ?? e.from} · ${e.subject}` });
  activity.sort((a, b) => (a.at < b.at ? 1 : -1));

  return {
    generatedAt: new Date().toISOString(),
    documentSettings: {mode:settings().documentCustomization||'conservative',bulkPaused:settings().bulkDocumentsPaused!==false},
    documents, documentUploads,
    center, workflowIntelligence:intelligenceWorkflow,
    intelligence: buildAdvanced(ROOT,list,savedOpportunities,qualitySnapshot(ROOT,documents),integrityItems(ROOT,list,documents)),
    tasks: (existsSync(join(ROOT,'local/app/tasks'))?readdirSync(join(ROOT,'local/app/tasks')):[]).filter(f=>f.endsWith('.json')).map(f=>{const t=json('local/app/tasks/'+f,{});let live=false;try{if(t.pid){process.kill(t.pid,0);live=true;}}catch{}return {id:t.jobId+'-'+t.kind,jobId:t.jobId,kind:t.kind,status:t.status==='running'&&!live?'interrupted':t.status,step:t.step||'',provider:t.provider||'',error:t.status==='done'?null:t.error,updatedAt:t.updatedAt};}).filter(t=>t.jobId&&t.status),
    providers: { localValidation:json('local/app/local-model-validation.json',null), ...json('local/app/providers.json', {providers: []}), selected: settings().provider || 'claude' },
    analytics: buildAnalytics(list, { statusLog: read('data/status-log.tsv'), history: read('data/scan-history.tsv'), opportunities: savedOpportunities, errors: automationInfo(auto).errors, receipts:json('local/app/submission-receipts.json',[]) }),
    summary: {
      scanned: read('data/scan-runs.tsv').split('\n').slice(1).reduce((n,l) => n + Number(l.split('\t')[4] || 0), 0) + readdirSync(join(ROOT, 'local/app')).filter(f => /^internship-search-.*\.json$/.test(f)).reduce((n,f) => n + Number(json('local/app/' + f, {}).scanned || 0), 0),
      discovered: populationCount('all'),
      internships: populationCount('internships'),
      prepared: populationCount('stage:Ready to apply'),
      awaitingReview: populationCount('documents'),
      evaluated: populationCount('evaluated'),
      strong: populationCount('strong'),
      submitted: populationCount('submitted-history'),
      interviews: populationCount('stage:Interviewing'),
      offers: populationCount('stage:Offer received'),
      rejections: populationCount('stage:Rejected'),
      followups: populationCount('followups'),
      pendingReview: populationCount('pending'),
      fresh: populationCount('fresh'),
      screened: populationCount('screened'),
      expired: populationCount('expired'),
    },
    charts: { discoveriesByDay: days, statusCounts, industryCounts, scoreBins: bins },
    jobs: withActionPriorities(list,center,documents).sort((a, b) => (b.score ?? -1) - (a.score ?? -1) || String(b.discovered).localeCompare(String(a.discovered))),
    activity: activity.slice(0, 200),
    followups: fu.entries,
    mail: { enabled: Boolean(json('local/mail-watch/config.json', {}).enabled), pending: json('local/mail-watch/pending.json', []) },
    search: { running: ['Searching','Evaluating','Stopping'].includes(workflow().control.status), lastDaily: (() => { try { return readdirSync(join(ROOT, 'local/daily')).filter((f) => /^\d{4}-\d{2}-\d{2}\.md$/.test(f)).sort().pop()?.slice(0, 10) ?? null; } catch { return null; } })() },
    automation: automationInfo(auto),
    root: ROOT,
  };
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  if (process.argv.includes('--write')) {refreshControlStatus(ROOT);if(!process.argv.includes('--local-only'))synchronizeEditedDocuments();}
  const data = buildAppData();
  if (process.argv.includes('--write')) {
    const out = join(ROOT, 'local/app/data.json');
    mkdirSync(dirname(out), { recursive: true });
    const temporary = out + `.${process.pid}.tmp`;
    writeFileSync(temporary, JSON.stringify(data),{mode:0o600});
    renameSync(temporary, out);
    console.log(`app-data: ${data.jobs.length} jobs → ${relative(ROOT, out)}`);
  } else console.log(JSON.stringify(data, null, 2));
}
