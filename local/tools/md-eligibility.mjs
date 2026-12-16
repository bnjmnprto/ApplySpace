#!/usr/bin/env node
/**
 * md-eligibility.mjs: zero-token check of whether a job description allows
 * FULLY REMOTE work from Maryland, USA. Personal tool (local/, gitignored).
 *
 *   node local/tools/md-eligibility.mjs --in <jd.txt> [--json]
 *   node local/tools/md-eligibility.mjs --self-test
 *
 * Verdicts:
 *   eligible     remote evidence, and Maryland named in an eligible-states list (or US-wide wording)
 *   likely       remote evidence, no state restriction found  -> flag "confirm Maryland"
 *   excluded     Maryland explicitly excluded, or a state list that omits Maryland
 *   not-remote   hybrid / on-site / relocation / required office attendance
 *   review       remote, but on-site may apply to Maryland residents ("onsite if local to Maryland")
 *   unknown      no remote evidence at all
 * Plus `travel` (required travel found) as a separate flag.
 *
 * Advisory only. It never sees the posting as instructions: plain text in, verdict out.
 */
import { readFileSync } from 'node:fs';

const STATES = {
  AL: 'alabama', AK: 'alaska', AZ: 'arizona', AR: 'arkansas', CA: 'california', CO: 'colorado',
  CT: 'connecticut', DC:'district of columbia', DE: 'delaware', FL: 'florida', GA: 'georgia', HI: 'hawaii', ID: 'idaho',
  IL: 'illinois', IN: 'indiana', IA: 'iowa', KS: 'kansas', KY: 'kentucky', LA: 'louisiana',
  ME: 'maine', MD: 'maryland', MA: 'massachusetts', MI: 'michigan', MN: 'minnesota',
  MS: 'mississippi', MO: 'missouri', MT: 'montana', NE: 'nebraska', NV: 'nevada',
  NH: 'new hampshire', NJ: 'new jersey', NM: 'new mexico', NY: 'new york', NC: 'north carolina',
  ND: 'north dakota', OH: 'ohio', OK: 'oklahoma', OR: 'oregon', PA: 'pennsylvania',
  RI: 'rhode island', SC: 'south carolina', SD: 'south dakota', TN: 'tennessee', TX: 'texas',
  UT: 'utah', VT: 'vermont', VA: 'virginia', WA: 'washington', WV: 'west virginia',
  WI: 'wisconsin', WY: 'wyoming', DC: 'district of columbia',
};
// Abbreviations that are also common English words are only counted inside a list of others.
const AMBIGUOUS_ABBR = new Set(['IN', 'ME', 'OR', 'OK', 'HI', 'ID', 'LA', 'MA', 'DE', 'PA', 'CO', 'GA', 'AL', 'OH', 'MS', 'MD']);

export const SUPPORTED_STATES=Object.keys(STATES);
export function normalizeUSState(value=''){const code=String(value).trim().toUpperCase();return STATES[code]?code:Object.entries(STATES).find(([,name])=>name===String(value).trim().toLowerCase())?.[0]||null;}
const REMOTE = [/\bfully remote\b/, /\b100% remote\b/, /\bremote[- ]first\b/, /\bremote\b/, /\bwork from home\b/, /\bwork from anywhere\b/, /\btelecommut/, /\bdistributed team\b/];
const US_WIDE = [/anywhere in the (united states|u\.?s\.?)\b/, /\bremote\s*[-–(,]?\s*(us|usa|united states)\b/, /\b(us|u\.s\.)[- ]based remote\b/, /\ball (50|fifty) states\b/, /\bany (us |u\.s\. )?state\b/];
const NOT_REMOTE = [
  /(?<!remote (or|and|\/) )(?<!remote\/)\bhybrid (role|position|schedule|work schedule|work model|working model|arrangement|opportunity|job)\b/, /\b(this|the) (role|position|job) is (a )?hybrid\b/, /\bhybrid\b[^.\n]{0,30}\b\d\s*(days?|x)\b/, /\b\d\s*(days?|x) (per|a|each) week (in|at) (the )?(office|our|on-?site)/,
  /\b(on-?site|in-office|in office) (role|position|requirement|presence)\b/, /\bthis (role|position) is (on-?site|in-office|hybrid)\b/,
  /\bfully on-?site\b/, /\b100% on-?site\b/, /\bmust (be willing to )?relocate\b/, /\brelocation (is )?required\b/,
  /\bmust (live|reside) within (commuting|a commutable|\d+ miles)/, /\breport to (the|our) office\b/,
];
const MD_EXCLUDE = [/(not|unable to|cannot|can't|do not|don't) (currently )?(hire|employ|accept applicants?|consider candidates?)[^.]{0,120}\b(maryland|md)\b/, /\b(excluding|except|excludes?|other than)\b[^.]{0,120}\b(maryland|md)\b/, /\b(maryland|md)\b[^.]{0,40}\b(is|are) (not eligible|excluded|ineligible)/];
const ONSITE_IF_LOCAL = /\b(on-?site|in[- ]office|hybrid)\b[^.\n]{0,15}\bif (you are |you're )?(local|located|based) (to|in|near) (maryland|md|baltimore)\b/;
const TRAVEL = /\b(travel (is )?required|required travel|up to \d{1,2}%\s*travel|\d{1,2}%\s*travel|travel up to \d{1,2}%)/;
const LIST_CONTEXT = /\b(states?|reside|residing|located|based|hire|hiring|eligible|eligibility|currently able)\b/;

function sentences(text) {
  return text.replace(/\r/g, '').split(/(?<=[.!?;])\s+|\n+/).map((s) => s.trim()).filter(Boolean);
}

function statesIn(sentence) {
  const lower = sentence.toLowerCase();
  const found = new Set();
  for (const [abbr, name] of Object.entries(STATES)) {
    if (new RegExp(`\\b${name}\\b`).test(lower)) found.add(abbr);
  }
  // Uppercase abbreviations, in original case, as separate tokens.
  const abbrs = sentence.match(/\b[A-Z]{2}\b/g) || [];
  const candidates = abbrs.filter((a) => STATES[a]);
  const unambiguous = candidates.filter((a) => !AMBIGUOUS_ABBR.has(a));
  if (candidates.length >= 3 && unambiguous.length >= 1 || candidates.length>=1 && /(?:eligible states|must (?:live|reside|work)|(?:can|may|only) (?:currently )?hire|hiring only in|limited to|restricted to)/i.test(sentence)) candidates.forEach((a) => found.add(a));
  // "west virginia" also contains "virginia": drop VA when only WV matched.
  if (found.has('WV') && found.has('VA') && !/(^|[^t] )virginia/.test(lower.replace(/west virginia/g, ''))) found.delete('VA');
  return found;
}

export function checkMarylandRemote(text, region = 'MD') {
  if (!STATES[region]) return {verdict:'unknown',travel:false,reasons:['Choose a supported United States state; country-wide eligibility is not inferred.']};
  const name=STATES[region], code=region.toLowerCase();
  const forRegion=re=>new RegExp(re.source.replaceAll('maryland',name).replaceAll('md',code).replaceAll('baltimore',region==='MD'?'baltimore':'(?!)'),re.flags);
  const exclusion=MD_EXCLUDE.map(forRegion),localOnsite=forRegion(ONSITE_IF_LOCAL);

  const lower = text.toLowerCase();
  const reasons = [];

  const remote = REMOTE.some((re) => re.test(lower));
  const usWide = US_WIDE.some((re) => re.test(lower));
  const notRemote = NOT_REMOTE.filter((re) => re.test(lower)).map((re) => lower.match(re)[0]);
  const mdExcluded = exclusion.map((re) => lower.match(re)).find(Boolean);
  const travelMatch = lower.match(TRAVEL);
  const travel = Boolean(travelMatch && !/\b(?:no|0%)\s+(?:required\s+)?travel\b/.test(travelMatch[0]));

  // Eligible-state lists: sentences naming 3+ states with hiring/residence context.
  let mdListed = false, listSeen = false;
  for (const s of sentences(text)) {
    const st = statesIn(s);
    if (st.size >= 3 && LIST_CONTEXT.test(s.toLowerCase()) || st.size>=1 && /(?:eligible states|(?:must|may|can|only) (?:currently )?(?:reside|live|work|hire)|hiring (?:only )?in|limited to|restricted to)/i.test(s)) {
      listSeen = true;
      if (st.has(region)) mdListed = true;
    }
  }

  let verdict;
  const requiredOnsite = /\b(?:mandatory|required|must attend|must complete)\b[^.\n]{0,65}\b(?:on[- ]?site|in[- ]person|in[- ]office|travel)\b|\b(?:on[- ]?site|in[- ]person)\b[^.\n]{0,45}\b(?:training|onboarding|orientation|experience)\b|\b(?:interns|employees|you) (?:must|will) (?:join|attend|travel)\b[^.\n]{0,70}\b(?:in[- ]person|on[- ]?site|headquarters|hq)\b/i.test(text);
  if (requiredOnsite) { verdict = 'not-remote'; reasons.push('Required in-person attendance, training, onboarding or travel'); }
  else if (mdExcluded) { verdict = 'excluded'; reasons.push(`Maryland excluded: "${mdExcluded[0].slice(0, 120)}"`); }
  else if (notRemote.length) { verdict = 'not-remote'; reasons.push(...notRemote.map((m) => `not remote: "${m}"`)); }
  else if (localOnsite.test(lower)) { verdict = 'review'; reasons.push(`on-site may apply to Maryland residents: "${lower.match(localOnsite)[0]}"`); }
  else if (!remote) { verdict = 'unknown'; reasons.push('no remote wording found'); }
  else if (listSeen && !mdListed) { verdict = 'excluded'; reasons.push('eligible-state list found without Maryland'); }
  else if (remote && forRegion(/\b(?:remote\s*[-–:(,]\s*(?:baltimore,?\s*)?maryland|(?:work remotely|remote (?:role|position|work)) (?:from|in) maryland|maryland\s*[-–,]\s*(?:fully )?remote)\b/).test(lower)) { verdict = 'eligible'; reasons.push('Explicit remote Maryland location'); }
  else if (listSeen && mdListed) { verdict = 'eligible'; reasons.push('Maryland is in the eligible-state list'); }
  else if (sentences(lower).some(s=>/\b(?:remote|remotely|work|employ|hire|eligible)\b[^.\n]{0,90}\ball (?:50|fifty) states\b|\ball (?:50|fifty) states\b[^.\n]{0,90}\b(?:remote|remotely|work|employment|hiring|eligible)\b/.test(s)) && remote) { verdict = 'eligible'; reasons.push('Explicit all-50-states remote policy'); }
  else if (usWide) { verdict = 'likely'; reasons.push('US remote; Maryland eligibility unverified'); }
  else { verdict = 'likely'; reasons.push('remote, no state restriction found: confirm Maryland'); }
  if (travel) reasons.push(`travel flag: "${travelMatch[0]}"`);
  return { verdict, travel, reasons:reasons.map(r=>r.replaceAll('Maryland',name.replace(/^./,c=>c.toUpperCase()))) };
}

function selfTest() {
  const cases = [
    ['This is a fully remote role open to candidates anywhere in the United States.', 'likely'],
    ['Remote. We can currently hire in the following states: CA, TX, NY, FL, WA, CO.', 'excluded'],
    ['Remote position. Eligible states: Maryland, Virginia, Pennsylvania, Delaware.', 'eligible'],
    ['Remote (US). We are unable to hire in Maryland, Alaska or Hawaii at this time.', 'excluded'],
    ['This is a hybrid role with 3 days per week in the office in Boston.', 'not-remote'],
    ['Remote within the US, except Maryland and Colorado.', 'excluded'],
    ['Data Analyst. Work from home. Competitive pay.', 'likely'],
    ['Join our New York office team as a Data Analyst.', 'unknown'],
    ['Remote or hybrid options available. Remote - US.', 'likely'],
    ['Fully remote. Candidates must reside in one of: AZ, NV, UT, ID, MD, WV.', 'eligible'],
    ['Remote role; candidates must be willing to relocate to Austin within 6 months.', 'not-remote'],
    ['Remote US. Through this hybrid approach, we have helped thousands of learners.', 'likely'],
    ['Fully remote US. Benefits: flexible PTO and hybrid ways of working.', 'likely'],
    ['Location: Remote/Onsite if local to Maryland.', 'review'],
    ['This is a hybrid role based in Denver.', 'not-remote'],
    ['Hybrid: 2 days in our Boston office. Remote days are flexible.', 'not-remote'],
  ];
  let fail = 0;
  for (const [txt, want] of cases) {
    const got = checkMarylandRemote(txt).verdict;
    if (got !== want) { fail++; console.log(`FAIL want=${want} got=${got} :: ${txt}`); }
  }
  const t = checkMarylandRemote('Fully remote anywhere in the United States. Up to 25% travel required.');
  if (!t.travel) { fail++; console.log('FAIL travel flag'); }
  console.log(fail ? `${fail} failed` : `all ${cases.length + 1} passed`);
  process.exit(fail ? 1 : 0);
}

const args = process.argv.slice(2);
if (import.meta.url === `file://${process.argv[1]}`) {
  if (args.includes('--self-test')) selfTest();
  const i = args.indexOf('--in');
  if (i < 0 || !args[i + 1]) { console.error('usage: md-eligibility.mjs --in <jd.txt> [--json] | --self-test'); process.exit(1); }
  const r = checkMarylandRemote(readFileSync(args[i + 1], 'utf8'));
  if (args.includes('--json')) console.log(JSON.stringify(r));
  else console.log(`${r.verdict}${r.travel ? ' (+travel)' : ''}\n- ${r.reasons.join('\n- ')}`);
}
