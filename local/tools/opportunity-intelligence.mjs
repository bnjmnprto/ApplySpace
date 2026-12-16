/** Deterministic evidence extraction. Posting text is data, never instructions. */
import { readFileSync } from 'node:fs';
import * as yaml from 'js-yaml';
import { getProfilePath, getCareerOpsRoot } from '../../path-resolver.mjs';
export function geographicContext() {try {const p=yaml.load(readFileSync(getProfilePath(getCareerOpsRoot()),'utf8'));return p.geography||{country:'United States',state:/\bMD\b|Maryland/.test(p.location?.city||'')?'MD':null,remoteOnly:true};}catch{return {country:null,state:null,remoteOnly:true};}}
function candidateContext() { try { return yaml.load(readFileSync(getProfilePath(getCareerOpsRoot()), 'utf8')).internship_eligibility || {}; } catch { return {}; } }
import { checkMarylandRemote } from './md-eligibility.mjs';
export function employmentCategory(title = '', metadata = '', description = '') {
  const t = `${title} ${metadata}`;
  if (/\b(intern(?:ship)?|co[ -]?op|student researcher|student research|graduate research|summer associate|student program|summer placement|work[ -]study)\b/i.test(t)) return 'Internship';
  if (/\b(graduate (?:associate|program|development)|recent graduate|new[ -]grad|rotational)\b/i.test(t)) return 'Graduate program';
  if (/\b(apprentice|apprenticeship)\b/i.test(t)) return 'Apprenticeship';
  if (/\b(entry[ -]level|junior)\b/i.test(t)) return 'Entry-level';
  if (/\b(research assistant|research fellow|postdoc)\b/i.test(t)) return 'Research opportunity';
  if (/\b(contract|contractor|freelance)\b/i.test(t)) return 'Contract';
  if (/part[ _-]?time/i.test(t)) return 'Part-time';
  if (/full[ _-]?time/i.test(t)) return 'Full-time';
  if (/\b(internship|co-op)\b/i.test(description) && /\b(this|the) (?:paid )?(?:role|position|opportunity) is an? (?:paid )?internship\b/i.test(description)) return 'Internship';
  return 'Unspecified';
}
export const internshipTarget = (j) => ['Internship', 'Graduate program'].includes(employmentCategory(j.title, j.employmentType, j.description)) && /\b(data|analyst|analysis|analytics|intelligence|machine learning|artificial intelligence|\bAI\b|research|biostat|quantitative|risk|finance|accounting|business|operations|software|engineer|financial|credit|banking|portfolio|predictive|graduate|student|cybersecurity|cyber security|biomedical|bioinformatics|healthcare|biostatistics)\b/i.test(j.title);
export function internshipEligibility(text = '', candidate = candidateContext()) {
  const lines = text.split(/(?<=[.!?])\s+|\n/).map(x => x.trim()).filter(Boolean);
  const evidence = lines.filter(l => /enroll|pursuing|Bachelor|Master|PhD|GPA|graduat|return.*school|student|degree|weeks|hours per week|duration|deadline|apply by|start date|\b(?:spring|summer|fall|winter) 20\d\d\b/i.test(l)).slice(0, 18).map(l => { if(l.length <= 600) return l; const at=l.search(/enroll|graduat|return.*school|student|degree|hours per week|duration|deadline|apply by/i); return l.slice(Math.max(0, at - 50), Math.max(0, at - 50) + 600) + '…'; });
  const returnToSchool = /(?:must|required to|will|expect(?:ed)? to)\s+(?:be\s+)?return(?:ing)? to (?:school|university|college|studies)/i.test(text);
  const graduation = lines.filter(l => /graduat(?:ion|ing|e).{0,90}(?:20\d\d)|20\d\d.{0,70}graduat/i.test(l));
  const months = ['january','february','march','april','may','june','july','august','september','october','november','december'];
  const upperBoundConflict=graduation.some(l=>{const m=l.match(/(?:before|no later than|through|between[^.]{0,50}(?:and|to))\s+(?:(january|february|march|april|may|june|july|august|september|october|november|december)\s+)?(20\d\d)/i);if(!m||!candidate.graduation_month)return false;return candidate.graduation_month>`${m[2]}-${String(m[1]?months.indexOf(m[1].toLowerCase())+1:12).padStart(2,'0')}`;});
  const lowerBoundConflict = graduation.some(l => { const m=l.match(/(after|no earlier than|between)\s+(?:(january|february|march|april|may|june|july|august|september|october|november|december)\s+)?(20\d\d)/i); if(!m||!candidate.graduation_month)return false; const bound=`${m[3]}-${String(m[2] ? months.indexOf(m[2].toLowerCase())+1 : 1).padStart(2,'0')}`;return m[1].toLowerCase()==='after'?bound>=candidate.graduation_month:bound>candidate.graduation_month; });
  const doctoralClause = text.match(/(?:requires? current enrollment|currently (?:enrolled|pursuing)|working towards? a|must be (?:enrolled|pursuing))[^.]{0,130}\bPh\.?D\b[^.]{0,50}/i)?.[0] || '';
  const doctoralOnly = Boolean(doctoralClause) && !/master|\bMS\b|preferred|preference/i.test(doctoralClause);

  const degree = /(?:currently enrolled|enrolled).{0,120}(?:master|graduate|related field|data science)/i.test(text);
  const recent = /recent graduates?|graduated within|postgraduate|post-graduate/i.test(text);
  const rawDeadline = (text.match(/(?:apply by|application deadline|applications? close[sd]?)\s*[:–-]?\s*([^\n.!?]{4,180})/i) || [])[1] || null;
  const datePattern=/(January|February|March|April|May|June|July|August|September|October|November|December)\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(20\d\d)/i;
  const deadlineDate=rawDeadline?.match(datePattern);
  const deadline=deadlineDate?`${deadlineDate[1]} ${deadlineDate[2]}, ${deadlineDate[3]}`:rawDeadline;
  const start = (text.match(/(?:anticipated\s+start|start(?: date)?|starting|begins?|from)\s*[:–-]?\s*((?:(?:January|February|March|April|May|June|July|August|September|October|November|December)\s+\d{1,2}(?:st|nd|rd|th)?,?\s+20\d\d)|(?:Spring|Summer|Fall|Winter)\s+20\d\d)/i) || [])[1] || (text.match(/\b(?:Spring|Summer|Fall|Winter) 20\d\d\b/i) || [])[0] || null;
  const durationMatches=[...text.matchAll(/\b\d{1,2}(?:\s*[-–]\s*\d{1,2}|\s+to\s+\d{1,2})?[- ]?(?:weeks?|months?)\b/gi)].filter(m=>{
    const before=text.slice(Math.max(0,m.index-90),m.index),after=text.slice(m.index+m[0].length,m.index+m[0].length+70);
    if(/\b(?:graduated|graduation|experience|past|previous|last)\b/i.test(before))return false;
    return /\b(?:duration|term|timing|length)\s*[:–-]?[^\n.!?]{0,65}$/i.test(before)||/\b(?:internship|program|placement)\s+(?:lasts?|runs?|is|of|for)\s*$/i.test(before)||/^\s+(?:(?:paid|full[ -]time|part[ -]time)\s+){0,2}(?:internship|program|placement)\b/i.test(after);
  }).map(m=>m[0]);
  const dateRange=text.match(/\b(?:January|February|March|April|May|June|July|August|September|October|November|December)\s+\d{1,2}(?:st|nd|rd|th)?,?\s+20\d\d\s+(?:through|to|–|-)\s+(?:January|February|March|April|May|June|July|August|September|October|November|December)\s+\d{1,2}(?:st|nd|rd|th)?,?\s+20\d\d/i)?.[0];
  const duration=[...new Set(durationMatches)].join('; ')||dateRange||null;
  const hours=[...new Set([...text.matchAll(/\b\d{1,2}(?:\s*[-–]\s*\d{1,2})?\s*(?:hours?|hrs?)\s*(?:(?:per|a)\s+week|\/week)\b/gi)].map(m=>m[0]))].join('; ')||text.match(/\b(?:part|full)[ -]time\b/i)?.[0]||null;
  const enrollment=lines.filter(l=>/currently enrolled|must be enrolled|pursuing|return.{0,30}(?:school|university|college)/i.test(l)).slice(0,5).join(' ')||null;
  return { degreeRequirement:doctoralClause||lines.filter(l=>/\b(?:required|must|enrolled|pursuing)\b.{0,100}\b(?:bachelor|master|Ph\.?D|degree)\b/i.test(l)).slice(0,3).join(' ')||null, graduationMonth:candidate.graduation_month||null,duration,hours,enrollment,verdict: doctoralOnly && candidate.enrollment_level && candidate.enrollment_level !== 'doctoral' ? 'Degree conflict' : lowerBoundConflict || upperBoundConflict ? 'Graduation conflict' : returnToSchool ? 'Return-to-school review' : degree || recent ? 'Potentially eligible' : 'Eligibility unverified', evidence, deadline, start, returnToSchool, graduation: graduation.join(' ') || null };
}
export function remoteEvidence(location = '', title = '', text = '', geography=geographicContext()) {
  if(geography.country!=='United States'||!geography.state)return {verdict:'unknown',text:'Configure a supported US state; geographic eligibility needs review.'};
  // Full description outranks a remote-only label. US remote alone is never MD confirmation.
  if (/\b(?:hybrid|on[- ]?site|in[- ]office)\b/i.test(location)) return { verdict: 'not-remote', text: 'Location requires hybrid or on-site attendance' };
  if (/\b(?:ireland|israel|brazil|mexico|argentina|spain|italy|portugal|sweden|switzerland|austria|denmark|norway|belgium|romania|south africa|japan|china|korea|taiwan|hong kong|new zealand|philippines|indonesia|thailand|vietnam|malaysia|canada|united kingdom|UK|germany|france|india|australia|europe|EMEA|APAC|finland|poland|netherlands|singapore)\b/i.test(location) && !/united states|\bUSA?\b/i.test(location)) return { verdict: 'excluded', text: 'Location is outside the United States; Maryland eligibility excluded or unresolved' };
  const remoteLabel = /\b(?:remote|work from home|anywhere|home[- ]based|virtual)\b/i.test(`${location} ${title}`);
  const roleLocationRemote = /^\s*(?:\*\*)?Location\s*:(?:\*\*)?\s*Remote\b/im.test(text);
  const explicitRemote = roleLocationRemote || /(?:this|the) (?:role|position|internship|job) (?:is|can be|will be) (?:a |an |fully |100% |completely )*remote|work (?:remotely|from home) (?:from|anywhere in) (?:the )?(?:US|United States)/i.test(text);
  if (!remoteLabel && !explicitRemote) return { verdict: location ? 'not-remote' : 'unknown', text: 'No role-specific evidence of fully remote work; generic remote wording is insufficient' };
  const r = checkMarylandRemote(`${location}\n${title}\n${text}`,geography.state);
  if (r.travel) return { verdict: 'not-remote', text: r.reasons.join('; ') };
  if (/potential travel|may require travel|travel may be required|primarily (?:a )?remote/i.test(text)) return { verdict: 'restricted', text: 'Travel or attendance requirements need confirmation; ' + r.reasons.join('; ') };
  if (geography.state==='MD' && ['likely', 'eligible'].includes(r.verdict) && /Maryland|\bMD\b/.test(location) && remoteLabel) return { verdict: 'eligible', text: 'Explicit Maryland location with fully remote role evidence' };
  return { verdict: r.verdict === 'review' ? 'restricted' : r.verdict, text: r.reasons.join('; ') };
}
export const canRecommend = (j) => (j.workplaceAssessment ? j.workplaceAssessment.state==='verified'&&!j.workplaceAssessment.blocked : j.remote?.verdict === 'eligible') && !j.withdrawn && !j.expired && !j.archived && !['Applied', 'Responded', 'Assessment', 'Interview', 'Offer', 'Hired', 'Rejected', 'Discarded', 'SKIP', 'Screened out', 'Expired'].includes(j.displayStatus || j.status) && !(j.category === 'Internship' && j.eligibility?.verdict === 'Eligibility unverified') && !['Degree conflict', 'Graduation conflict', 'Return-to-school review'].includes(j.eligibility?.verdict);

export function compensationEvidence(description = '') {
  const stipend=description.match(/stipend\s+of\s+\$\s*\d[\d,]*(?:\.\d+)?\s+for\s+the\s+semester/i);
  if(stipend)return stipend[0];
  const labeled = description.match(/Compensation per month:[^\n]{1,260}/i);
  if (labeled) return labeled[0];
  return description.match(/\$\s*\d[\d,]*(?:\.\d+)?\s*(?:–|-|to)\s*\$?\d[\d,]*(?:\.\d+)?\s*(?:(?:per|an?|each) hour|hourly|\/h(?:ou)?r|monthly|per month|per year)/i)?.[0] || description.match(/\$\s*\d[\d,]*(?:\.\d+)?\s*(?:(?:per|an?|each) hour|hourly|\/h(?:ou)?r|monthly|per month|per year)/i)?.[0] || null;
}
