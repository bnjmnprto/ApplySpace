#!/usr/bin/env node
import {workplacePreferences,classifyWorkplace,assessWorkplace} from './workplace.mjs';
import { readOfficialPDF } from './official-pdf-source.mjs';
import { responsibilityMatch } from './career-pathways.mjs';
/** Internship discovery reuses the existing public ATS providers and HTTP guards.
 * No AI, no tracker writes. Evidence and provenance live in local/app/opportunities.json.
 * A failed/blocked board never makes its old postings expire.
 */
import { readFileSync, mkdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import * as yaml from 'js-yaml';
import greenhouse from '../../providers/greenhouse.mjs';
import ashby from '../../providers/ashby.mjs';
import lever from '../../providers/lever.mjs';
import { fetchJson, fetchText } from '../../providers/_http.mjs';
import { robotsAllows } from '../../robots-check.mjs';
import { boardTruncation } from '../../lib/board-truncation.mjs';
import { fetchJdFromPage } from '../../lib/jd-page-fetch.mjs';
import { getCareerOpsRoot } from '../../path-resolver.mjs';
import { internshipTarget, employmentCategory, internshipEligibility, remoteEvidence, compensationEvidence } from './opportunity-intelligence.mjs';
import { readJSON, writeJSON } from './operation.mjs';
const ROOT = getCareerOpsRoot();
const workplacePrefs=workplacePreferences(yaml.load(readFileSync(join(ROOT,'config/profile.yml'),'utf8'))||{});
const workplaceAllowed=j=>!assessWorkplace(j,workplacePrefs,classifyWorkplace(j)).blocked;
const providers = [ashby, greenhouse, lever];
const arg = process.argv.indexOf('--max');
const widened=process.argv.includes('--pathways');
const max = arg >= 0 ? Number(process.argv[arg + 1]) : 80;
const portals = yaml.load(readFileSync(join(ROOT, 'portals.yml'), 'utf8'));
const supplements = [
  { name: 'OpenSesame', careers_url: 'https://job-boards.greenhouse.io/opensesame', notes: 'Education Technology; Official careers page links this board: https://www.opensesame.com/about/job-openings (verified 2026-12-14)' },
  { name: 'G2', careers_url: 'https://jobs.ashbyhq.com/G2', notes: 'Technology & AI; Official AI Engineering Intern posting https://jobs.ashbyhq.com/G2/95a9509c-ef18-4386-af96-f9ba88eb8537 verified 2026-12-14; MD remains unverified' },
  { name: 'Bayesian Health', careers_url: 'https://jobs.ashbyhq.com/bayesianhealth', notes: 'Healthcare; Official Data Science internship posting verified 2026-12-13' },
  { name: 'Wurl', careers_url: 'https://job-boards.greenhouse.io/wurljobs', notes: 'Technology & AI; Official remote Data Engineering internship verified 2026-12-13' },
  { name: 'Amplify', careers_url: 'https://jobs.ashbyhq.com/amplify', notes: 'Education Technology; Board linked by https://amplify.com/careers/' },
  { name: 'Datacor', careers_url: 'https://job-boards.greenhouse.io/datacor', notes: 'Technology & AI; Employer ATS https://job-boards.greenhouse.io/datacor/jobs/5242412007' },
];
const entries = [...supplements, ...portals.tracked_companies.filter(c => c.enabled !== false)].map(entry => ({ entry, provider: providers.find(p => p.detect(entry)) })).filter(x => x.provider);
const namesIndex = process.argv.indexOf('--names');
const names = namesIndex >= 0 ? new RegExp(process.argv[namesIndex + 1], 'i') : null;
const previous = readJSON('local/app/internship-search.json');
const stored = new Map(readJSON('local/app/opportunities.json', []).map(j => [j.url, j]));
for (const j of stored.values()) { j.remote = remoteEvidence(j.location, j.title, j.description || ''); j.eligibility = internshipEligibility(j.description || ''); }
const cursor = previous.cursor || 0;
const selected = names ? entries.filter(x => names.test(x.entry.name)).slice(0, max) : [ ...entries.slice(0, supplements.length), ...entries.slice(supplements.length + cursor), ...entries.slice(supplements.length, supplements.length + cursor) ].slice(0, max);
const pagesFilterIndex=process.argv.indexOf('--pages-filter'),pagesFilter=pagesFilterIndex>=0?process.argv[pagesFilterIndex+1]:null;
const backoffPath=join(ROOT,'local/app/source-backoff.json');const backoffs=existsSync(backoffPath)?JSON.parse(readFileSync(backoffPath,'utf8')):{};
const healthPath=join(ROOT,'local/app/source-health.json');const health=existsSync(healthPath)?JSON.parse(readFileSync(healthPath,'utf8')):{};
const summary = { boardResults:[],startedAt: new Date().toISOString(), boards: 0, scanned: 0, matched: 0, new: 0, excluded: 0, errors: [], cursor: (cursor + Math.max(0, max - supplements.length)) % Math.max(1, entries.length - supplements.length) };
const lastHost = new Map(), blockedHosts = new Set();
const wait = ms => new Promise(r => setTimeout(r, ms));
async function guarded(url, opts, reader) {
  const host = new URL(url).host;
  if (blockedHosts.has(host)) throw Error('Host backed off after rate limit or challenge');
  const policy = await robotsAllows(url);
  if (!policy.allowed) throw Error(policy.reason);
  const gap = Math.max(1200, (policy.crawlDelay || 0) * 1000);
  await wait(Math.max(0, gap - (Date.now() - (lastHost.get(host) || 0))));
  lastHost.set(host, Date.now());
  try { return await reader(url, { ...opts, timeoutMs: opts?.timeoutMs || 30000 }); }
  catch (e) { if ([429, 403].includes(e.status)) { blockedHosts.add(host); e.status = 403; } throw e; }
}
const ctx = { transport: 'http', fetchJson: (u,o) => guarded(u,o,fetchJson), fetchText: (u,o) => guarded(u,o,fetchText) };
mkdirSync(join(ROOT, 'local/app'), { recursive: true });
for (const { entry, provider } of selected) {
  if (existsSync(join(ROOT, 'local/app/workflow.cancel'))) break;
  while (existsSync(join(ROOT, 'local/app/workflow.pause'))) { if (existsSync(join(ROOT, 'local/app/workflow.cancel'))) break; await wait(1000); }
  if (existsSync(join(ROOT, 'local/app/workflow.cancel'))) break;
  try {
    const jobs = await provider.fetch(entry, ctx);
    summary.boards++; summary.scanned += jobs.length;summary.boardResults.push({company:entry.name,url:entry.careers_url,provider:provider.id,status:boardTruncation(jobs)?'partial':'success',count:jobs.length,checkedAt:new Date().toISOString()});
    const current = new Set(jobs.map(j => j.url));
    // Only successful, complete board fetches can expire previously seen listings.
    for (const old of stored.values()) if (!boardTruncation(jobs) && old.board === entry.careers_url && !current.has(old.url)) old.liveness = 'expired';
    for (const j of jobs.filter(j=>widened?responsibilityMatch(j)&&workplaceAllowed(j):internshipTarget(j)||responsibilityMatch(j)&&/intern|graduate|student/i.test(j.title))) {
      const remote = remoteEvidence(j.location, j.title, j.description || '');
      if(!workplaceAllowed(j)){summary.excluded++;continue;}
      summary.matched++;
      if (['not-remote', 'excluded'].includes(remote.verdict)) summary.excluded++;
      const old = stored.get(j.url);
      if (!old) summary.new++;
      const salary = j.salary?.posted ? `$${j.salary.posted.min ?? j.salary.min}–$${j.salary.posted.max ?? j.salary.max}/${j.salary.period || 'year'}` : j.salary ? `$${j.salary.min}–$${j.salary.max} ${j.salary.currency || ''}/year` : compensationEvidence(j.description);
      stored.set(j.url, { ...j, salary, remote, industry: (entry.notes || '').split(';')[0] || null, category: employmentCategory(j.title, j.employmentType, j.description), eligibility: internshipEligibility(j.description), discovered: old?.discovered || new Date().toISOString(), checkedAt: new Date().toISOString(), liveness: j.description ? 'active' : 'uncertain', board: entry.careers_url, provider: provider.id, posted: j.postedAt ? new Date(j.postedAt).toISOString() : null, repostOf: [...stored.values()].find(x => x.url !== j.url && x.company === j.company && x.title === j.title)?.url || null });
    }
    health[entry.careers_url]=summary.boardResults.at(-1);writeJSON('local/app/source-health.json',health);
    console.log(`${entry.name}: ${jobs.length} postings`);
  } catch(e) { summary.boardResults.push({company:entry.name,url:entry.careers_url,status:'error',checkedAt:new Date().toISOString(),message:e.message});health[entry.careers_url]=summary.boardResults.at(-1);writeJSON('local/app/source-health.json',health);summary.errors.push({ company: entry.name, message: String(e.message).slice(0,300) }); console.log(`${entry.name}: ${e.message}`); }
  writeJSON('local/app/opportunities.json', [...stored.values()]);
  writeJSON('local/app/internship-search.json', { ...summary, updatedAt: new Date().toISOString() });
}
// Curated employer pages with schema.org JobPosting, using the existing extractor.
// The registry stores URLs only; every run re-reads the employer's live evidence.
for (const source of readJSON('local/app/internship-pages.json', []).filter(s=>!pagesFilter||s.url.includes(pagesFilter))) {
  const host=new URL(source.url).hostname;if(backoffs[host]?.until>Date.now()){summary.errors.push({company:source.url,message:'Source cooling down after a refusal; no retry before '+new Date(backoffs[host].until).toISOString()});continue;}
  if (existsSync(join(ROOT, 'local/app/workflow.cancel'))) break;
  try {
    const policy = await robotsAllows(source.url);
    if (!policy.allowed) throw Error(policy.reason);
    await wait(Math.max(1200, (policy.crawlDelay || 0) * 1000));
    const result = source.type==='pdf'?await readOfficialPDF(source):await fetchJdFromPage(source.url, 30000, 20000);
    if (!result || result.closed || !result.text) {
      if (result?.closed && stored.has(source.url)) stored.get(source.url).liveness = 'expired';
      throw Error(result?.evidence || 'Employer posting could not be confirmed');
    }
    const description = result.text;
    const title = description.match(/^# (.+)$/m)?.[1];
    const company = description.match(/^\*\*Company:\*\* (.+)$/m)?.[1];
    const location = description.match(/^\*\*Location:\*\* (.+)$/m)?.[1] || '';
    if (!title || !company) throw Error('Posting has no attributable title or employer');
    const old = stored.get(source.url), eligibility = internshipEligibility(description);
    const remote = remoteEvidence(location, title, description);
    stored.set(source.url, { url: source.url, title, company, location, description, remote, eligibility, category: employmentCategory(title), salary: compensationEvidence(description), posted: old?.posted || null, discovered: old?.discovered || new Date().toISOString(), checkedAt: result.checkedAt||new Date().toISOString(), liveness: 'active', board: source.url, provider: 'employer-schema', industry: source.industry });
    health[source.url]={company, url:source.url,status:'success',count:1,checkedAt:result.checkedAt||new Date().toISOString()};writeJSON('local/app/source-health.json',health);
    summary.scanned++; summary.matched++; if (!old) summary.new++;
    console.log(`${company}: ${title} (${remote.verdict})`);
  } catch(e) {if(/HTTP (?:429|403|401)/.test(e.message)){backoffs[host]={until:Date.now()+3600000,reason:e.message};writeJSON('local/app/source-backoff.json',backoffs);}health[source.url]={company:source.company||source.url,url:source.url,status:'error',message:e.message,checkedAt:new Date().toISOString()};writeJSON('local/app/source-health.json',health);summary.errors.push({ company: source.url, message: e.message }); }
}
writeJSON('local/app/opportunities.json', [...stored.values()]);
summary.finishedAt = new Date().toISOString();
writeJSON(`local/app/internship-search-${summary.startedAt.replace(/[:.]/g, '-')}.json`, summary);
writeJSON('local/app/internship-search.json', summary);
console.log(JSON.stringify(summary));
