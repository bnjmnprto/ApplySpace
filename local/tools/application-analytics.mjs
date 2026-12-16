import { parseStatusLog,foldObservations } from '../../funnel-velocity.mjs';
import { readFileSync } from 'node:fs';
import * as yaml from 'js-yaml';
import { fileURLToPath } from 'node:url';
const states=yaml.load(readFileSync(fileURLToPath(new URL('../../templates/states.yml',import.meta.url)),'utf8')).states;
export const documentsReady=j=>['Résumé','Cover letter'].every(kind=>['.pdf','.docx'].every(ext=>j.materials.some(m=>m.kind===kind&&m.name?.endsWith(ext))));
/** Historical analytics: no invented dates, rates, salary periods or source attribution. */
export function rows(tsv) {const lines=String(tsv||'').trim().split('\n'),head=lines.shift()?.split('\t')||[];return lines.filter(Boolean).map(l=>Object.fromEntries(l.split('\t').map((v,i)=>[head[i],v])));}
const SUBMITTED=['Applied','Responded','Assessment','Interview','Offer','Hired','Rejected'];
const RESPONSE=['Responded','Assessment','Interview','Offer','Hired','Rejected'];
const median=a=>{const s=a.toSorted((a,b)=>a-b);return s.length?(s[Math.floor((s.length-1)/2)]+s[Math.ceil((s.length-1)/2)])/2:null;};
const rate=(n,d)=>d?n/d*100:null;
export function compensation(text) {
  if(!text || /CAD|EUR|GBP|monthly|per month|\/mo|stipend/i.test(text))return null;
  const period=/(?:per|an?|each) hour|hourly|\/\s*h(?:ou)?r\b/i.test(text)?'USD / hour':/annual|year|\/yr|\bk\b|\d{2,3},\d{3}/i.test(text)?'USD / year':null;
  if(!period || !/\$|USD/i.test(text))return null;
  const normalized=text.replace(/,/g,'');
  const range=normalized.match(/(?:\$\s*|USD\s*)(\d+(?:\.\d+)?)\s*(k)?\s*(?:–|-|to)\s*\$?\s*(\d+(?:\.\d+)?)\s*(k)?/i);
  const values=range?[Number(range[1])*(range[2]?1000:1),Number(range[3])*(range[4]||range[2]?1000:1)]:[...normalized.matchAll(/(?:\$\s*|USD\s*)(\d+(?:\.\d+)?)\s*(k)?/gi)].map(m=>Number(m[1])*(m[2]?1000:1));
  return values.length?{period,min:Math.min(...values),max:Math.max(...values)}:null;
}
export function buildAnalytics(jobs,{statusLog='',history='',opportunities=[],errors=[],receipts=[]}={}) {
  const parsed=parseStatusLog(statusLog,states),timelines=foldObservations(parsed.observations),transitions=[...timelines].flatMap(([num,entries])=>entries.map(t=>({num,...t}))),sources=new Map(rows(history).map(r=>[r.url,r.portal]));
  for(const o of opportunities)if(!sources.has(o.url))sources.set(o.url,o.provider||o.source||new URL(o.url).hostname);
  const sample=jobs.map(j=>{const log=transitions.filter(t=>String(t.num)===String(j.trackerNum));const stages=new Set([j.status,...log.flatMap(t=>[t.from,t.to])]);const submitted=[...stages].some(s=>SUBMITTED.includes(s));
    const applied=log.filter(t=>t.dayMath&&t.to==='Applied').map(t=>t.date).sort()[0];
    const response=log.filter(t=>t.dayMath&&RESPONSE.includes(t.to)&&t.date>=applied).map(t=>t.date).sort()[0];
    const delay=applied&&response?(Date.parse(response)-Date.parse(applied))/86400000:null;
    return {j,submitted,responded:[...stages].some(s=>RESPONSE.includes(s)),interview:[...stages].some(s=>['Interview','Offer','Hired'].includes(s)),offer:[...stages].some(s=>['Offer','Hired'].includes(s)),delay:Number.isFinite(delay)&&delay>=0?delay:null,rejected:[...stages].includes('Rejected'),source:sources.get(j.url)||'Unknown source'};});
  const submitted=sample.filter(s=>s.submitted), responded=submitted.filter(s=>s.responded).length, interviews=submitted.filter(s=>s.interview).length,offers=submitted.filter(s=>s.offer).length;
  const grouped=(key,all=sample)=>{const groups=new Map();for(const s of all){const k=key(s),g=groups.get(k)||{label:k,total:0,submitted:0,responded:0,interviews:0,offers:0,delays:[]};g.total++;g.submitted+=+s.submitted;g.responded+=+s.responded;g.interviews+=+s.interview;g.offers+=+s.offer;if(s.delay!==null)g.delays.push(s.delay);groups.set(k,g);}return [...groups.values()].map(({delays,...g})=>({...g,medianResponseDays:median(delays),datedResponses:delays.length})).sort((a,b)=>b.submitted-a.submitted||b.total-a.total);};
  const salaries=jobs.map(j=>compensation(j.salary)).filter(Boolean);
  const skills=new Map(), gaps=new Map();
  const lexicon={Python:/\bpython\b/i,SQL:/\bsql\b/i,R:/\bR programming\b|\bR language\b/i,'Machine learning':/\bmachine learning\b/i,Excel:/\bexcel\b/i,Tableau:/\btableau\b/i,'Power BI':/\bpower bi\b/i,AWS:/\baws\b|amazon web services/i,Azure:/\bazure\b/i,Databricks:/\bdatabricks\b/i,Spark:/\b(?:apache )?spark\b/i,Statistics:/\bstatistic(?:s|al)\b/i};
  const docs=new Map(opportunities.map(o=>[o.url,o.description||'']));
  for(const j of jobs){const jd=docs.get(j.url)||'';for(const [k,re]of Object.entries(lexicon))if(re.test(jd))skills.set(k,(skills.get(k)||0)+1);for(const gap of new Set(j.report?.gaps||[]))gaps.set(gap,(gaps.get(gap)||0)+1);}
  const counts=m=>[...m].map(([label,count])=>({label,count})).sort((a,b)=>b.count-a.count);
  return {submitted:submitted.length,responded,interviews,offers,responseRate:rate(responded,submitted.length),interviewRate:rate(interviews,submitted.length),offerRate:rate(offers,submitted.length),medianResponseDays:median(submitted.map(s=>s.delay).filter(x=>x!==null)),responseDateCoverage:submitted.filter(s=>s.delay!==null).length,
    funnel:[{label:'Evaluated',count:jobs.filter(j=>j.score!=null).length},{label:'Prepared',count:jobs.filter(j=>j.documentsApproved===true&&documentsReady(j)).length},{label:'Submitted',count:submitted.length},{label:'Responded',count:responded},{label:'Interview',count:interviews},{label:'Offer',count:offers}],
    industries:grouped(s=>s.j.industry||'Other / unlabeled',submitted),employers:grouped(s=>s.j.company,submitted),sources:grouped(s=>s.source),categories:grouped(s=>s.j.category||'Unspecified',submitted),
    scoreBands:grouped(s=>{const found=receipts.filter(r=>r.jobId===s.j.id&&r.url===s.j.url&&r.status==='recorded'&&r.candidateConfirmed);const score=found.length===1?found[0].qualificationScore:null;return !Number.isFinite(score)?'Unknown submitted score':score>=4.5?'4.5–5.0':score>=4?'4.0–4.4':score>=3.5?'3.5–3.9':'Below 3.5';},submitted),
    resumeVersions:grouped(s=>{const receipt=receipts.filter(r=>r.jobId===s.j.id&&r.url===s.j.url&&r.status==='recorded'&&r.candidateConfirmed);const files=receipt.length===1?receipt[0].files.filter(f=>f.kind==='resume'):[];const versions=[...new Set(files.map(f=>`${f.documentId} · v${f.revision}`))];return versions.length===1?versions[0]:'Unknown submitted résumé version';},submitted),
    rejections:submitted.filter(s=>s.rejected).length,
    compensation:['USD / hour','USD / year'].map(period=>({label:period,count:salaries.filter(s=>s.period===period).length,median:median(salaries.filter(s=>s.period===period).map(s=>(s.min+s.max)/2))})),
    compensationBins:[...['USD / hour','USD / year'].flatMap(period=>{const edges=period==='USD / hour'?[0,20,30,40,60,Infinity]:[0,50000,75000,100000,150000,Infinity];return edges.slice(0,-1).map((lo,i)=>({period,label:period==='USD / hour'?(edges[i+1]===Infinity?'$60+':`$${lo}–${edges[i+1]}`):(edges[i+1]===Infinity?'$150k+':`$${lo/1000}–${edges[i+1]/1000}k`),count:salaries.filter(s=>s.period===period&&(s.min+s.max)/2>=lo&&(s.min+s.max)/2<edges[i+1]).length}));})],
    skills:counts(skills),gaps:counts(gaps),jdCoverage:jobs.filter(j=>docs.has(j.url)).length,totalRecords:jobs.length,sourceErrors:errors.length,
    notes:'Historical stages include archived records and status transitions, including interview → rejected. Response includes rejection. Dates come only from the transition ledger; missing history stays unknown. Skills count mentions per available full posting, not confirmed requirements. Compensation medians use disclosed USD range midpoints, separated by period; monthly, mixed-currency and ambiguous pay are excluded.'};
}
