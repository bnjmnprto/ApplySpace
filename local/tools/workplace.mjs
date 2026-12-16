/** Employer evidence only. Geographic permission is separate from workplace and fit. */
import {checkMarylandRemote,SUPPORTED_STATES,normalizeUSState} from './md-eligibility.mjs';
import {namedStates} from './location-eligibility.mjs';
import {homeCountryCodes,namesPlaceOutsideHome,countryNameFromIso,isAssignedCountryCode} from '../../providers/_country.mjs';
export const ARRANGEMENTS=['remote','hybrid','onsite','unspecified'];
export const LABELS={remote:'Remote',hybrid:'Hybrid',onsite:'On-site',unspecified:'Unspecified'};
const escape=s=>String(s).replace(/[.*+?^${}()|[\]\\]/g,'\\$&');
const norm=s=>String(s||'').normalize('NFKC').trim().toLowerCase();
export function workplacePreferences(profile={}){
 if(profile.workplace?.version===1)return validatePreferences(profile.workplace);
 const g=profile.geography||{},state=g.state||(/\bMD\b|Maryland/.test(profile.location?.city||'')?'MD':'');
 return {version:1,arrangements:{remote:'preferred',hybrid:g.remoteOnly===false?'acceptable':'excluded',onsite:g.remoteOnly===false?'acceptable':'excluded'},locations:[{country:g.country||profile.location?.country||'United States',region:state,city:profile.location?.city||'',postal:'',latitude:null,longitude:null}],maxCommuteKm:null,relocate:false,nationwideRemote:true,internationalRemote:false,legacy:true};
}
export function validatePreferences(input){
 if(!input||typeof input!=='object'||Array.isArray(input))throw Error('Workplace preferences must be an object');
 const arrangements=Object.fromEntries(['remote','hybrid','onsite'].map(k=>[k,input.arrangements?.[k]]));
 if(Object.values(arrangements).some(v=>!['preferred','acceptable','excluded'].includes(v))||Object.values(arrangements).every(v=>v==='excluded'))throw Error('Select at least one preferred or acceptable workplace arrangement');
 if(!Array.isArray(input.locations)||!input.locations.length||input.locations.length>20)throw Error('Provide 1–20 preferred locations');
 const locations=input.locations.map(l=>{const result={};for(const k of ['country','region','city','postal']){if(typeof (l[k]??'')!=='string'||String(l[k]||'').length>200)throw Error('Invalid location text');result[k]=String(l[k]||'').trim();}if(!result.country)throw Error('Country is required for each location');if(result.country.length===2&&isAssignedCountryCode(result.country.toUpperCase()))result.country=countryNameFromIso(result.country.toUpperCase());if(homeCountryCodes([result.country]).has('US')&&normalizeUSState(result.region))result.region=normalizeUSState(result.region);for(const [k,limit] of [['latitude',90],['longitude',180]]){const value=l[k];result[k]=value==null||value===''?null:Number(value);if(result[k]!=null&&(!Number.isFinite(result[k])||Math.abs(result[k])>limit))throw Error('Invalid geographic coordinates');}if((result.latitude==null)!==(result.longitude==null))throw Error('Supply both latitude and longitude, or leave both blank');return result;});
 const maxCommuteKm=input.maxCommuteKm==null||input.maxCommuteKm===''?null:Number(input.maxCommuteKm);if(maxCommuteKm!=null&&(!Number.isFinite(maxCommuteKm)||maxCommuteKm<0||maxCommuteKm>2000))throw Error('Maximum commute must be 0–2000 km or blank');
 for(const k of ['relocate','nationwideRemote','internationalRemote'])if(typeof input[k]!=='boolean')throw Error('Workplace switches must be true or false');
 return {version:1,arrangements,locations,maxCommuteKm,relocate:input.relocate,nationwideRemote:input.nationwideRemote,internationalRemote:input.internationalRemote};
}
export function classifyWorkplace(posting={}){
 const source=posting.url||null,evidence=[],found=new Set();
 const add=(kind,text,field)=>{found.add(kind);evidence.push({text:String(text).slice(0,700),source,field});};
 if(posting.isRemote===true||posting.remote===true)add('remote','Employer structured remote flag','employer workplace metadata');
 const metadata=String(posting.workplaceType||posting.workplace_type||posting.workplaceArrangement||'').trim();
 if(/^(remote|fully remote|telecommute)$/i.test(metadata))add('remote',metadata,'employer workplace metadata');
 if(/^hybrid$/i.test(metadata))add('hybrid',metadata,'employer workplace metadata');
 if(/^(on[ -]?site|in[ -]?office|office)$/i.test(metadata))add('onsite',metadata,'employer workplace metadata');
 const location=String(posting.location||''),title=String(posting.title||''),description=String(posting.description||'');
 for(const [field,value] of [['location',location],['title',title],['description',description]]){
  const clauses=value.split(/\n|(?<=[.!?])\s+/).map(s=>s.trim()).filter(Boolean);
  for(const line of clauses){
   if(/\b(?:no|not|never|without)\s+(?:a |an |any )?(?:remote|hybrid|on[ -]?site|office attendance)/i.test(line)&&!/not (?:a )?remote/i.test(line))continue;
   if(/\bhybrid\b/i.test(line)&&(field==='location'||field==='title'||/\b(?:role|position|job|work|schedule|arrangement|model)|\bdays?\b/i.test(line)))add('hybrid',line,field);
   if(/\b(?:on[ -]?site|in[ -]?office)\b/i.test(line)&&(field==='location'||field==='title'||/\b(?:role|position|job) (?:is|will be)|\b(?:fully|100%) on[ -]?site/i.test(line)))add('onsite',line,field);
   if(/\b(?:fully remote|100% remote|remote[ -]first|work from home|work from anywhere|telecommut\w*|this (?:position|role|job) is (?:a )?remote|remote (?:role|position|job|work arrangement))\b/i.test(line)||((field==='location'||field==='title')&&/\bremote\b/i.test(line)&&!/not (?:a )?remote|remote (?:sensing|control|device|access|monitoring)/i.test(line)))add('remote',line,field);
   if(/\b(?:not (?:a )?remote|remote (?:work )?(?:is )?not (?:available|permitted)|must (?:work|be) (?:fully )?on[ -]?site)\b/i.test(line))add('onsite',line,field);
  }
 }
 const clauses=description.split(/\n|(?<=[.!?])\s+/).filter(Boolean);
 const attendance=clauses.find(s=>/\b(?:\d|one|two|three|four|five)\s*days?\s*(?:per|a|each|\/)?\s*week\b.*\b(?:office|on[ -]?site)|\b(?:office|on[ -]?site)\b.*\b(?:\d|one|two|three|four|five)\s*days?\b/i.test(s))||null;
 if(attendance&&!found.has('onsite'))add('hybrid',attendance,'office attendance');
 const alternatives=/\b(?:remote\s*(?:or|\/)\s*hybrid|hybrid\s*(?:or|\/)\s*remote)\b/i.test([title,location,description].join(' '));
 const arrangement=alternatives?'unspecified':found.has('hybrid')&&!found.has('onsite')?'hybrid':found.size===1?[...found][0]:'unspecified';
 const office=posting.officeLocation;const officeText=typeof office==='string'?office:office&&typeof office==='object'?[office.name,office.city,office.region,office.country].filter(x=>typeof x==='string').join(', '):'';
 const officeLocation=officeText||clauses.find(s=>/\b(?:office (?:location|address)|based at our|office is (?:located )?in)\s*[:–-]?/i.test(s))||(['hybrid','onsite'].includes(arrangement)?location:null);
 const restriction=clauses.filter(s=>/\b(?:eligible (?:states|countries)|cannot hire|not eligible|must (?:reside|live|be (?:based|located))|residen(?:ce|cy|ts)|only (?:in|from)|time[ -]?zone|(?:EST|PST|UTC|GMT|CET|Eastern|Pacific) (?:hours|time)|work authori[sz])/i.test(s)).map(s=>s.slice(0,700));
 return {version:1,arrangement,label:LABELS[arrangement],advertisedOptions:[...found],evidence:evidence.slice(0,12),officeLocation:officeLocation||null,officeAttendance:attendance,timeZoneRequirements:restriction.filter(s=>/zone|hours|time/i.test(s)),residencyRequirements:restriction.filter(s=>/resid|must (?:live|be based|be located)/i.test(s)),geographicRestrictions:restriction,source,checkedAt:posting.checkedAt||null,limitations:found.size>1&&arrangement==='unspecified'?['Conflicting or alternative workplace evidence; review the employer posting.']:[]};
}
export function distanceKm(a,b){for(const p of [a,b])if(!p||!Number.isFinite(p.latitude)||!Number.isFinite(p.longitude)||Math.abs(p.latitude)>90||Math.abs(p.longitude)>180)return null;const rad=n=>n*Math.PI/180,dlat=rad(b.latitude-a.latitude),dlon=rad(b.longitude-a.longitude),h=Math.sin(dlat/2)**2+Math.cos(rad(a.latitude))*Math.cos(rad(b.latitude))*Math.sin(dlon/2)**2;return 6371.0088*2*Math.asin(Math.sqrt(Math.min(1,Math.max(0,h))));}
const coordinates=p=>{const a=p.coordinates||p.geo||{};const latitude=a.latitude??a.lat,longitude=a.longitude??a.lng??a.lon;return Number.isFinite(latitude)&&Number.isFinite(longitude)?{latitude,longitude}:null;};
export function assessWorkplace(posting,prefs,workplace=classifyWorkplace(posting)){
 const arrangement=workplace.arrangement,alignment=arrangement==='unspecified'?'unknown':prefs.arrangements[arrangement],reasons=[];
 let state='unknown',commuteKm=null;const text=[posting.location,posting.description].filter(Boolean).join('\n');
 if(alignment==='excluded')reasons.push('Advertised '+workplace.label+' arrangement is excluded by your preferences.');
 if(arrangement==='remote'){
  const results=prefs.locations.map(l=>{
   const countryCodes=homeCountryCodes([l.country]);const us=countryCodes.has('US');
   if(us&&normalizeUSState(l.region)){const r=checkMarylandRemote(text,normalizeUSState(l.region));return r.verdict==='eligible'?'verified':r.verdict==='excluded'?'ineligible':r.verdict==='not-remote'?'unverified':'unverified';}
   const country=escape(l.country),region=escape(l.region);const remoteClauses=text.split(/\n|(?<=[.!?])\s+/).filter(s=>/remote|resid|eligible|hire|located|based|provinces?|states?/i.test(s));
   const excluded=remoteClauses.some(s=>new RegExp('(?:cannot hire|not eligible|excluding|except|do not hire)[^.]{0,100}\\b'+(region||country)+'\\b','i').test(s));if(excluded)return 'ineligible';
   const countryEvidence=remoteClauses.some(s=>new RegExp('(?:eligible countries|remote (?:in|from)|work (?:remotely )?from|reside in|based in)[^.]{0,80}\\b'+country+'\\b','i').test(s));
   const regionEvidence=!l.region||remoteClauses.some(s=>new RegExp('(?:eligible (?:states|provinces|regions)|reside in|remote (?:in|from))[^.]{0,150}\\b'+region+'\\b','i').test(s))||remoteClauses.some(s=>/all (?:states|provinces|regions)/i.test(s));
   return countryEvidence&&regionEvidence?'verified':'unverified';
  });
  state=results.includes('verified')?'verified':results.every(s=>s==='ineligible')?'ineligible':'unverified';
  const explicitlyWorldwide=/\b(?:work from anywhere in the world|remote worldwide|worldwide remote|any country|all countries)\b/i.test(text);
  if(prefs.internationalRemote&&explicitlyWorldwide&&state!=='ineligible')state='verified';
  const homes=homeCountryCodes(prefs.locations.map(l=>l.country));
  if(!prefs.internationalRemote&&homes.size&&namesPlaceOutsideHome(posting.location||'',homes,false))state='ineligible';
  if(!prefs.nationwideRemote&&!prefs.internationalRemote){const city=prefs.locations.some(l=>l.city&&norm(posting.location).includes(norm(l.city)));if(!city&&state==='verified')state='unverified';}
  reasons.push(state==='verified'?'Employer location evidence supports a configured residence. Work authorization and time-zone availability still require review.':state==='ineligible'?'Employer geographic restrictions exclude the configured residence.':'Remote is advertised; geographic employment permission requires employer confirmation.');
 }else if(['hybrid','onsite'].includes(arrangement)){
  const distances=prefs.locations.map(l=>distanceKm(l,coordinates(posting))).filter(x=>x!=null);commuteKm=distances.length?Math.min(...distances):null;
  const exact=prefs.locations.some(l=>{const field=norm(posting.location||workplace.officeLocation);const bounded=value=>value&&new RegExp('(?:^|[^\\p{L}\\p{N}])'+escape(norm(value))+'(?=$|[^\\p{L}\\p{N}])','iu').test(field);const city=bounded(l.city),postal=bounded(l.postal);const homes=homeCountryCodes([l.country]);const states=namedStates(String(posting.location||''));const region=!l.region||(homes.has('US')&&normalizeUSState(l.region)?states.includes(normalizeUSState(l.region)):bounded(l.region)||norm(posting.region||posting.state)===norm(l.region));return (city||postal)&&region&&(!homes.size||!namesPlaceOutsideHome(posting.location||'',homes,false));});
  if(commuteKm!=null&&prefs.maxCommuteKm!=null)state=commuteKm<=prefs.maxCommuteKm?'verified':prefs.relocate?'unverified':'ineligible';else if(exact&&prefs.maxCommuteKm==null)state='verified';else state='unverified';
  reasons.push(commuteKm!=null?`Straight-line distance: ${commuteKm.toFixed(1)} km; not road distance or travel time.`:'No verified coordinate pair; commuting distance is unknown.');
  const homes=homeCountryCodes(prefs.locations.map(l=>l.country));if(!prefs.relocate&&homes.size&&namesPlaceOutsideHome(posting.location||'',homes,false)){state='ineligible';reasons.push('Employer office is outside the configured countries and relocation is excluded.')}
  if(prefs.relocate&&state!=='verified')reasons.push('Willingness to relocate requires a reviewed destination and employer agreement; it does not confirm eligibility.');
 }else reasons.push('No sufficiently specific employer workplace evidence.');
 const legacyRestriction=prefs.legacy&&['not-remote','excluded'].includes(posting.remote?.verdict)&&!/^No role-specific|^No remote wording|^No remote/i.test(posting.remote?.text||'');if(legacyRestriction){reasons.push(posting.remote.text);state='ineligible'}
 return {state,alignment:alignment||'unknown',blocked:alignment==='excluded'||state==='ineligible',label:state==='verified'?'Geography supported':state==='ineligible'?'Geographically ineligible':state==='unverified'?'Geography requires review':'Geography unknown',reasons,commuteKm:commuteKm==null?null:Math.round(commuteKm*10)/10,distanceMethod:'Haversine straight-line; no geocoding or route service',officeAttendance:workplace.officeAttendance,officeLocation:workplace.officeLocation,source:posting.url||null,checkedAt:posting.checkedAt||null};
}
export function passesWorkplaceFilters(job,selections=[]){return !selections.length||selections.includes(job.workplace?.arrangement||'unspecified');}
