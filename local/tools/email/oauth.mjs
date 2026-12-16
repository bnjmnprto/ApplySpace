/** Desktop authorization-code + PKCE. Tokens only travel through private pipes and Keychain. */
import {createServer} from 'node:http';import {randomBytes,createHash} from 'node:crypto';import {readFileSync} from 'node:fs';
const request=JSON.parse(readFileSync(0,'utf8'));const microsoft=['outlook','microsoft365'].includes(request.provider);if(!microsoft&&request.provider!=='gmail')throw Error('OAuth provider unsupported');
const tenant=microsoft?'common':null;
const tokenURL=microsoft?`https://login.microsoftonline.com/${tenant}/oauth2/v2.0/token`:'https://oauth2.googleapis.com/token';
const scopes=microsoft?'openid profile email offline_access https://graph.microsoft.com/Mail.Read':'openid email https://www.googleapis.com/auth/gmail.readonly';
const abort=new AbortController();let server,timer;const parent=process.ppid;const watchdog=setInterval(()=>{if(process.ppid!==parent){abort.abort();server?.close();process.exit(125)}},500);watchdog.unref();
function done(code,message){if(timer)clearTimeout(timer);server?.close();console.log(JSON.stringify({type:'error',code,message}));process.exitCode=2;}
async function exchange(body){const r=await fetch(tokenURL,{method:'POST',redirect:'error',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:new URLSearchParams(body),signal:AbortSignal.any([abort.signal,AbortSignal.timeout(25000)])});if(!r.ok)throw Error(r.status===400?'authentication':'network');const value=await r.json();if((value.scope||'').split(/\s+/).some(s=>s==='https://mail.google.com/'||/gmail\.(?:modify|send|compose)|Mail\.(?:ReadWrite|Send)/i.test(s)))throw Error('scope');if(!value.access_token||/Mail\.(?:ReadWrite|Send)|gmail\.(?:modify|send|compose)/i.test(value.scope||''))throw Error('scope');return {...value,expires_at:Date.now()+Math.max(60,Number(value.expires_in||3600))*1000};}
process.on('SIGTERM',()=>{abort.abort();server?.close();process.exit(0)});
try{
 if(typeof request.clientId!=='string'||!request.clientId.trim()||request.clientId.length>1000)throw Error('registration');
 if(request.mode==='refresh'){
  if(!request.refresh_token)throw Error('authentication');
  const value=await exchange({client_id:request.clientId,...(request.clientSecret?{client_secret:request.clientSecret}:{}),grant_type:'refresh_token',refresh_token:request.refresh_token,scope:scopes});console.log(JSON.stringify({type:'tokens',secret:{...request,...value}}));
 }else{
 const verifier=randomBytes(48).toString('base64url'),state=randomBytes(32).toString('base64url'),challenge=createHash('sha256').update(verifier).digest('base64url');let accepted=false;
 server=createServer(async(req,res)=>{
  try{const host=microsoft?'localhost':'127.0.0.1';if(req.method!=='GET'||req.headers.host!==`${host}:${server.address().port}`||!['127.0.0.1','::ffff:127.0.0.1'].includes(req.socket.remoteAddress))throw Error('callback');const u=new URL(req.url,redirect);if(u.pathname!=='/oauth/callback'||u.searchParams.get('state')!==state||accepted)throw Error('callback');accepted=true;
   if(u.searchParams.get('error')){res.writeHead(200,{'Content-Type':'text/plain','Cache-Control':'no-store'});res.end('Authorization cancelled. You may return to ApplySpace.');done('cancelled','Authorization was cancelled or denied. No account was connected.');return;}
   const code=u.searchParams.get('code');if(!code||code.length>8192)throw Error('callback');
   const value=await exchange({client_id:request.clientId,...(request.clientSecret?{client_secret:request.clientSecret}:{}),code,code_verifier:verifier,redirect_uri:redirect,grant_type:'authorization_code'});
   let identity={};const identityURL=microsoft?'https://graph.microsoft.com/oidc/userinfo':'https://gmail.googleapis.com/gmail/v1/users/me/profile';const r=await fetch(identityURL,{method:'GET',redirect:'error',headers:{Authorization:'Bearer '+value.access_token},signal:AbortSignal.any([abort.signal,AbortSignal.timeout(15000)])});if(r.ok)identity=await r.json();
   res.writeHead(200,{'Content-Type':'text/plain','Cache-Control':'no-store'});res.end('ApplySpace received your authorization. Return to the application. You can close this tab.');
   clearTimeout(timer);server.close();console.log(JSON.stringify({type:'tokens',address:identity.emailAddress||identity.email||null,identityVerified:!!(identity.emailAddress||identity.email),secret:{provider:request.provider,clientId:request.clientId,...(request.clientSecret?{clientSecret:request.clientSecret}:{}),...value}}));
  }catch{res.writeHead(400,{'Content-Type':'text/plain','Cache-Control':'no-store'});res.end('Authorization response was refused. Return to ApplySpace and retry.');if(accepted)done('authentication','Provider authorization could not be verified. Check the registered client, redirect URI and read-only consent.');}
 });
 await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(0,'127.0.0.1',resolve)});
 const redirect=`http://${microsoft?'localhost':'127.0.0.1'}:${server.address().port}/oauth/callback`;
 const auth=new URL(microsoft?`https://login.microsoftonline.com/${tenant}/oauth2/v2.0/authorize`:'https://accounts.google.com/o/oauth2/v2/auth');
 for(const [k,v]of Object.entries({client_id:request.clientId,redirect_uri:redirect,response_type:'code',scope:scopes,state,code_challenge:challenge,code_challenge_method:'S256',login_hint:request.address||'',...(microsoft?{prompt:'select_account'}:{access_type:'offline',prompt:'consent'})}))auth.searchParams.set(k,v);
 console.log(JSON.stringify({type:'authorization',url:auth.href}));timer=setTimeout(()=>{abort.abort();done('timeout','Sign-in timed out. No account was connected.');},180000);
 }
}catch(error){done(error.message==='registration'?'registration':'authentication','Authorization is unavailable. Register the desktop OAuth client and verify provider consent settings.');}
