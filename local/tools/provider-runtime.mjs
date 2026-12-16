/** Explicit provider routing. Subscription metadata is checked without model calls.
 * Local Ollama never pulls models, follows redirects, or accepts cloud models.
 */
import { spawn } from 'node:child_process';
import {cycleSignal,cycleBoundary,requestSignal} from './cycle-runtime.mjs';
import { accessSync, constants } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { getCareerOpsRoot } from '../../path-resolver.mjs';
import { readJSON, writeJSON, settings } from './operation.mjs';
import { spawnHeadlessCli } from '../../web/src/lib/spawn-cli.mjs';
import { claudeCliArgs } from '../../web/src/lib/claude-invocation.mjs';
import { CAPS } from '../../web/src/lib/worker-capabilities.mjs';
export const PROVIDERS = ['claude', 'codex', 'ollama'];
const ROOT = getCareerOpsRoot();
export function findBinary(name) { return [join(homedir(),'.local/bin',name),'/usr/local/bin/'+name,'/opt/homebrew/bin/'+name,...(process.env.PATH||'').split(':').map(p=>join(p,name))].find(p=>{try{accessSync(p,constants.X_OK);return true;}catch{return false;}}); }
export function subscriptionEnvironment(env = process.env) {
  const clean={...env};
  for(const key of Object.keys(clean)) if(/^(?:OPENAI|ANTHROPIC|CODEX)_.*(?:API_KEY|BASE_URL|AUTH_TOKEN)$/.test(key) || ['CLAUDE_CODE_USE_BEDROCK','CLAUDE_CODE_USE_VERTEX','CLAUDE_CODE_OAUTH_TOKEN'].includes(key)) delete clean[key];
  return clean;
}
function command(bin,args,timeout=20000) { return new Promise((resolve,reject)=>{ const p=spawn(bin,args,{cwd:ROOT,env:subscriptionEnvironment(),stdio:['ignore','pipe','pipe'],signal:cycleSignal()}); let out='',err='';p.stdout.on('data',c=>out+=c);p.stderr.on('data',c=>err+=c);const t=setTimeout(()=>p.kill('SIGTERM'),timeout);p.on('error',reject);p.on('close',code=>{clearTimeout(t);resolve({code,out,err});}); }); }
export function interpretCodex(account, limits) {
  const buckets=Object.values(limits?.rateLimitsByLimitId || {codex:limits?.rateLimits}).filter(Boolean);
  const rows=buckets.flatMap(b=>[['Session',b.primary],['Week',b.secondary]].filter(([,w])=>w).map(([label,w])=>({label: `${b.limitId || 'Codex'} ${label}`,percent:w.usedPercent,resets:w.resetsAt?new Date(w.resetsAt*1000).toLocaleString('en-US',{timeZone:'America/New_York'}):null})));
  const hasPaidFallback=buckets.some(b=>b.credits?.hasCredits || b.credits?.unlimited);
  const creditStateKnown=buckets.length>0&&buckets.every(b=>b.credits?.hasCredits===false&&b.credits?.unlimited===false);
  const ok=creditStateKnown && !hasPaidFallback && account?.type==='chatgpt' && limits?.ordinaryUsageAllowed === true && rows.length>0 && rows.every(r=>Number.isFinite(r.percent)&&r.percent<80) && !buckets.some(b=>b.rateLimitReachedType || b.spendControlReached);
  return {id:'codex',name:'Codex · ChatGPT subscription',available:ok,status:ok?'ready':'paused',reason:!creditStateKnown&&!hasPaidFallback?'Paid-credit fallback status cannot be verified; inference is blocked':hasPaidFallback?'Codex paid credits are available and this CLI has no verified per-run credit-disable switch. Inference is blocked to prevent charges.':account?.type!=='chatgpt'?'ChatGPT sign-in required; API-key billing is disabled':ok?'Included allowance verified. No credit fallback.':'Included usage unavailable or at 80%; credits and resets are not used',rows};
}
export function interpretClaudeUsage(text,version,code=0) {
  const v=String(version).match(/(\d+)\.(\d+)\.(\d+)/);
  const modern=v&&(Number(v[1])>2||(Number(v[1])===2&&(Number(v[2])>1||Number(v[3])>=236)));
  const rows=String(text||'').split('\n').flatMap(line=>{const m=line.match(/^\s*(Current (?:session|week)[^:]*):\s*(\d+(?:\.\d+)?)%\s*used\b(.*)$/i);return m?[{label:m[1],percent:Number(m[2]),resets:m[3].match(/resets\s+(.+)$/i)?.[1]||null}]:[];});
  const extra=/usage[ -]credits|extra usage|additional usage/i.test(text),stale=/last.known|cached|unavailable|rate.limit|failed to (?:fetch|load)/i.test(text);
  const available=Boolean(modern&&code===0&&rows.length>=2&&rows.some(r=>/session/i.test(r.label))&&rows.some(r=>/week/i.test(r.label))&&!extra&&!stale&&rows.every(r=>Number.isFinite(r.percent)&&r.percent<80));
  return {id:'claude',name:'Claude · subscription',available,status:available?'ready':'paused',reason:extra?'Claude usage credits are enabled; inference blocked to prevent extra charges':!modern?'CLI cannot reliably disclose enabled usage credits; inference blocked':available?'Fresh included allowance below 80%; usage-credit fallback disabled':'Claude usage is exhausted, above 80%, stale or cannot be verified',rows};
}
async function codexMetadata(bin) {
  return new Promise((resolve,reject)=>{
    const p=spawn(bin,['app-server'],{cwd:ROOT,env:subscriptionEnvironment(),stdio:['pipe','pipe','pipe'],signal:cycleSignal()});let buf='',started=false;const result={};
    const timer=setTimeout(()=>{p.kill();reject(Error('Codex usage metadata timed out'));},20000);
    const finish=()=>{clearTimeout(timer);p.kill();resolve(result);};p.on('error',reject);p.stderr.resume();
    p.stdout.setEncoding('utf8');p.stdout.on('data',c=>{buf+=c;let i;while((i=buf.indexOf('\n'))>=0){let e;try{e=JSON.parse(buf.slice(0,i));}catch{}buf=buf.slice(i+1);if(!e)continue;
      if(e.id===1&&!started){started=true;p.stdin.write(JSON.stringify({method:'initialized',params:{}})+'\n');for(const [id,method,params] of [[2,'account/read',{refreshToken:false}],[3,'account/rateLimits/read',{}]])p.stdin.write(JSON.stringify({id,method,params})+'\n');}
      if(e.id===2)result.account=e.result?.account || {type:'unknown'};
      if(e.id===3)result.limits=e.result || {};
      if(result.account&&result.limits)finish();
    }});
    p.stdin.write(JSON.stringify({id:1,method:'initialize',params:{clientInfo:{name:'career_ops',version:'2.0.0'},capabilities:{experimentalApi:true}}})+'\n');
  });
}
export const localModelSafe = (model) => Boolean(model?.name) && !/cloud|https?:\/\//i.test(model.name) && !model.remote_host && !model.remoteHost && !model.remote_model && !model.remoteModel;
async function localFetch(route, body) { const r=await fetch('http://127.0.0.1:11434'+route,{method:body?'POST':'GET',redirect:'error',headers:body?{'Content-Type':'application/json'}:undefined,body:body?JSON.stringify(body):undefined,signal:requestSignal(15000)});if(!r.ok)throw Error(`Local Ollama HTTP ${r.status}`);return r.json(); }
export async function checkProvider(id) {
  cycleBoundary();let result;
  try {
    if(!PROVIDERS.includes(id))throw Error('Unsupported provider');
    if(id==='codex') {const bin=findBinary('codex');if(!bin)throw Error('Codex CLI is not installed');const meta=await codexMetadata(bin);result=interpretCodex(meta.account,meta.limits);}
    if(id==='claude') {
      const bin=findBinary('claude');if(!bin)throw Error('Claude CLI is not installed');const a=await command(bin,['auth','status']);let auth;try{auth=JSON.parse(a.out);}catch{}
      if(!auth?.loggedIn||auth.authMethod!=='claude.ai')throw Error('Claude subscription sign-in required; API-key billing is disabled');
      const version=await command(bin,['--version']);
      const u=await command(bin,['-p','/usage','--output-format','json','--setting-sources','','--settings','{"disableAllHooks":true}'],45000);let text='';try{text=JSON.parse(u.out).result||'';}catch{}
      result=interpretClaudeUsage(text,version.out,u.code);


    }
    if(id==='ollama') {
      const tags=await localFetch('/api/tags');const models=(tags.models||[]).filter(localModelSafe).map(m=>m.name);const selected=settings().ollamaModel || models[0];
      if(!models.includes(selected))throw Error('Choose an installed local model; cloud models and automatic downloads are disabled');
      const info=await localFetch('/api/show',{model:selected});if(!localModelSafe({name:selected,...info}))throw Error('Model uses a remote backend; refused');
      result={id,name:'Ollama · local only',available:true,status:'ready',reason:'Installed local weights; no cloud fallback or model downloads',rows:[],models,model:selected};
    }
  } catch(e) { result={id,name:id,available:false,status:'unavailable',reason:e.message,rows:[]}; }
  const catalog=readJSON('local/app/providers.json',{providers:[]});result.checkedAt=new Date().toISOString();catalog.providers=[...catalog.providers.filter(p=>p.id!==id),result];catalog.selected=settings().provider || 'claude';writeJSON('local/app/providers.json',catalog);return result;
}
export async function refreshProviders(){return await Promise.all(PROVIDERS.map(checkProvider));}
export async function generateContent(prompt,{provider=settings().provider||'claude',maxTokens=6000,onProgress=()=>{},onChunk=()=>{}}={}) {
  cycleBoundary();const signal=cycleSignal();const health=await checkProvider(provider);cycleBoundary();
  if(!health.available){const e=Error(health.reason);e.paused=true;throw e;}
  if(provider==='ollama') {
    const body={model:health.model,prompt,format:'json',stream:true,think:false,keep_alive:0,options:{num_ctx:32768,num_predict:maxTokens,temperature:0.15}};
    const requestController=new AbortController();const inferenceSignal=AbortSignal.any([requestSignal(15*60000),requestController.signal]);
    const res=await fetch('http://127.0.0.1:11434/api/generate',{method:'POST',redirect:'error',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),signal:inferenceSignal});if(!res.ok)throw Error(`Local inference HTTP ${res.status}`);
    const reader=res.body.getReader(),dec=new TextDecoder();let buf='',text='',reason='';
    try {for(;;){cycleBoundary();const {done,value}=await reader.read();if(done)break;buf+=dec.decode(value,{stream:true});let i;while((i=buf.indexOf('\n'))>=0){const l=buf.slice(0,i);buf=buf.slice(i+1);if(!l)continue;const e=JSON.parse(l);if(e.error)throw Error(e.error);text+=e.response||'';onChunk(e.response||'');if(e.done)reason=e.done_reason;onProgress({type:'status',msg:`Local model · ${text.length.toLocaleString()} characters`});}}
    if(reason!=='stop')throw Error('Local output incomplete or context/output limit reached; draft retained, never marked ready');return text;
    } finally {requestController.abort(Error('Inference stream closed'));await reader.cancel().catch(()=>{});}
  }
  // The existing audited CLI sandbox is reused. The model receives all evidence;
  // no network, writes, or shell permission is needed for content generation.
  const args=provider==='claude'?[...claudeCliArgs({kind:'pdf',prompt}),'--setting-sources','','--settings','{"disableAllHooks":true}','--no-session-persistence']:['exec','--ignore-user-config','--ephemeral','--json','-c','forced_login_method="chatgpt"','-c','model_provider="openai"',prompt];
  cycleBoundary();const child=spawnHeadlessCli(findBinary(provider),args,{cwd:ROOT,env:subscriptionEnvironment()},{cliId:provider,capabilities:CAPS.localReadOnly});
  return await new Promise((resolve,reject)=>{const abort=()=>child.kill('SIGTERM');signal?.addEventListener('abort',abort,{once:true});let raw='',err='';child.stdout.on('data',c=>{raw+=c;onChunk(String(c));onProgress({type:'status',msg:`${provider} generating…`});});child.stderr.on('data',c=>err+=c);child.on('error',reject);const timer=setTimeout(()=>child.kill('SIGTERM'),12*60000);child.on('close',code=>{clearTimeout(timer);signal?.removeEventListener('abort',abort);if(signal?.aborted)return reject(signal.reason);if(code!==0){const e=Error(/limit|quota|credits/i.test(err+raw)?`${provider} usage limit; choose an available provider or resume after reset`:`${provider} failed: ${err.slice(-500)}`);e.paused=/limit|quota|credits/i.test(err+raw);return reject(e);}let text='';for(const line of raw.split('\n')){try{const e=JSON.parse(line);if(provider==='codex'&&e.type==='item.completed'&&e.item?.type==='agent_message')text+=e.item.text||'';if(provider==='claude'&&e.type==='assistant')text+=(e.message?.content||[]).filter(x=>x.type==='text').map(x=>x.text).join('');}catch{}}resolve(text||raw);});});
}
if(process.argv[1]?.endsWith('/provider-runtime.mjs')&&process.argv.includes('--check'))console.log(JSON.stringify(await refreshProviders()));
