import {createHash} from 'node:crypto';
export const SKILLS=['Python','SQL','R','Excel','Tableau','Power BI','Java','JavaScript','TypeScript','AWS','Azure','Docker','Git','Statistics','Machine learning','Deep learning','NLP','Data visualization','Data analysis','Research'];
const escaped=s=>s.replace(/[.*+?^${}()|[\]\\]/g,'\\$&');
export function observedSkills(text=''){return SKILLS.filter(s=>new RegExp(`(?<![a-z0-9])${escaped(s)}(?![a-z0-9])`,'i').test(text));}
const tokens=s=>String(s||'').toLowerCase().match(/[a-z][a-z0-9+#]{1,}/g)||[];
/** Explicitly lexical overlap, not a trained semantic model or hiring probability. */
export function lexicalSimilarity(a,b){const x=new Set(tokens(a)),y=new Set(tokens(b));return x.size&&y.size?[...x].filter(t=>y.has(t)).length/Math.sqrt(x.size*y.size):null;}
export const DEFAULT_WEIGHTS={skills:.5,role:.25,education:.15,experience:.1};
export function explainMatch(candidate,posting,weights=DEFAULT_WEIGHTS){
 const description=String(posting.description||''),skills=observedSkills(description),verified=new Set((candidate.skills||[]).map(s=>String(s).toLowerCase()));
 const matched=skills.filter(s=>verified.has(s.toLowerCase())),missing=skills.filter(s=>!verified.has(s.toLowerCase()));
 const clauses=description.split(/[.!?\n]+/).filter(Boolean);
 const required=clauses.filter(s=>/\brequir|\bmust\b|minimum/i.test(s));
 const preferred=clauses.filter(s=>/prefer|nice to have|bonus/i.test(s));
 const years=description.match(/\b(\d{1,2})\+?\s+years? (?:of )?(?:professional |relevant )?experience/i)?.[1];
 const degree=/\b(?:master|bachelor|doctoral|PhD)\b/i.exec(required.join(' '))?.[0]?.toLowerCase();
 const level={bachelor:1,master:2,doctoral:3,phd:3};
 const parts={skills:skills.length?matched.length/skills.length:null,role:lexicalSimilarity((candidate.roles||[]).join(' '),posting.title),education:degree&&candidate.degreeLevel?Number((level[candidate.degreeLevel]||0)>=(level[degree]||4)):null,experience:years&&Number.isFinite(candidate.professionalYears)?Math.min(1,candidate.professionalYears/Number(years)):null};
 if(Object.values(weights).some(v=>!Number.isFinite(v)||v<0)||!Object.values(weights).some(v=>v>0))throw Error('Nonnegative matching weights with a positive total required');
 const total=Object.keys(parts).reduce((n,k)=>n+(weights[k]||0),0),known=Object.keys(parts).reduce((n,k)=>n+(parts[k]===null?0:weights[k]||0),0);
 return {version:1,fingerprint:createHash('sha256').update(JSON.stringify({candidate,posting,weights})).digest('hex'),score:known?Math.round(100*Object.keys(parts).reduce((n,k)=>n+(parts[k]??0)*(weights[k]||0),0)/known):null,coverage:total?Math.round(100*known/total):0,components:Object.entries(parts).map(([name,value])=>({name,value,weight:weights[name]||0,evidence:value===null?'Insufficient verified information':name==='skills'?matched.join(', '):name==='role'?'Lexical title overlap':name==='education'?`Explicit ${degree} requirement`:`Explicit ${years} years requirement`})),matched,missing,required:required.slice(0,8),preferred:preferred.slice(0,8),limitations:['Evidence coverage is not statistical confidence.','Missing candidate facts remain unknown; independent projects are not professional tenure.','Supplementary 0–100 score does not replace saved 1–5 evaluations or remote eligibility.','No semantic inference or LLM call is made.']};
}
