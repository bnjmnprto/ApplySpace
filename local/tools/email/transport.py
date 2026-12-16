"""Bounded, read-only email transport. Credentials arrive only on a private stdin pipe.
No credential files, logging, SMTP, message writes or external AI calls exist here.
"""
import sys,json,ssl,imaplib,email,email.policy,re,datetime as dt,urllib.request,urllib.parse,urllib.error,base64,socket
sys.path.insert(0,str(__import__('pathlib').Path(__file__).resolve().parents[1]/'mail-watch'))
from imap_fetch import ReadOnlyIMAP,text_of,ReadOnlyViolation
class ReadOnlyTransport(ReadOnlyIMAP):
 def _command(self,name,*args):
  if name not in {'CAPABILITY','LOGIN','AUTHENTICATE','EXAMINE','SEARCH','FETCH','LOGOUT','NOOP','UID'}:raise ReadOnlyViolation('Read-only transport refused a mailbox-modifying operation')
  return super()._command(name,*args)
class NoRedirect(urllib.request.HTTPRedirectHandler):
 def redirect_request(self,*args,**kwargs):return None

def emit(value):print(json.dumps(value),flush=True)
def safe_get(url,token,provider,opener=None):
 parsed=urllib.parse.urlsplit(url);host='gmail.googleapis.com' if provider=='gmail' else 'graph.microsoft.com';prefix='/gmail/v1/users/me/' if provider=='gmail' else '/v1.0/me/'
 if parsed.scheme!='https' or parsed.hostname!=host or parsed.port not in (None,443) or parsed.username or parsed.fragment or not parsed.path.startswith(prefix):raise ValueError('Email API endpoint was refused')
 request=urllib.request.Request(url,headers={'Authorization':'Bearer '+token,'Accept':'application/json'},method='GET');opener=opener or urllib.request.build_opener(NoRedirect(),urllib.request.HTTPSHandler(context=ssl.create_default_context()))
 with opener.open(request,timeout=20) as response:
  raw=response.read(2*1024*1024+1)
  if len(raw)>2*1024*1024:raise ValueError('Provider response exceeded the safety limit')
  return json.loads(raw)
def clean_html(text):return re.sub(r'\s+',' ',re.sub(r'<[^>]+>',' ',re.sub(r'(?is)<(script|style).*?</\1>',' ',text)))[:4000]
def gmail_body(payload):
 if payload.get('mimeType')=='text/plain' and payload.get('body',{}).get('data'):
  raw=payload['body']['data'];return base64.urlsafe_b64decode(raw+'='*(-len(raw)%4)).decode('utf-8','replace')[:4000]
 for part in payload.get('parts',[]):
  value=gmail_body(part)
  if value:return value
 if payload.get('mimeType')=='text/html' and payload.get('body',{}).get('data'):
  raw=payload['body']['data'];return clean_html(base64.urlsafe_b64decode(raw+'='*(-len(raw)%4)).decode('utf-8','replace'))
 return ''
def run(config,secret,mode='sync',fetch=safe_get,imap_factory=ReadOnlyTransport):
 provider=config['provider'];days=max(1,min(90,int(config.get('lookbackDays',14))));maximum=max(1,min(500,int(config.get('maxMessages',300))));cursor=config.get('cursor') or {};count=0
 if provider in ('yahoo','icloud','imap'):
  host={'yahoo':'imap.mail.yahoo.com','icloud':'imap.mail.me.com'}.get(provider,config.get('host',''));port=int(config.get('port',993))
  if not re.fullmatch(r'[A-Za-z0-9.-]{1,253}',host) or host.startswith('-') or not 1<=port<=65535:raise ValueError('Invalid encrypted IMAP server settings')
  m=imap_factory(host,port,ssl_context=ssl.create_default_context(),timeout=20)
  try:
   m.login(config['address'],secret['password']);typ,_=m.select('INBOX',readonly=True)
   if typ!='OK':raise ValueError('INBOX is unavailable for read-only access')
   uidvalidity=str((m.response('UIDVALIDITY')[1] or [b''])[0].decode())
   if mode=='test':emit({'type':'tested','readOnly':True});return
   since=(dt.date.today()-dt.timedelta(days=days)).strftime('%d-%b-%Y');typ,data=m.uid('SEARCH',None,'SINCE',since)
   if typ!='OK':raise ValueError('Read-only message search failed')
   previous=int(cursor.get('lastUID',0)) if cursor.get('uidValidity')==uidvalidity else 0
   uids=[u for u in (data[0].split() if data and data[0] else []) if int(u)>previous];latest=previous
   # Consume oldest first. Never advance past messages omitted by the batch limit.
   for uid in sorted(uids,key=int)[:maximum]:
    typ,content=m.uid('FETCH',uid,'(BODY.PEEK[]<0.131072>)')
    if typ!='OK' or not content or not isinstance(content[0],tuple):raise ValueError('Message fetch interrupted; checkpoint retained')
    message=email.message_from_bytes(content[0][1],policy=email.policy.default)
    emit({'type':'message','message':{'message_id':str(message.get('Message-ID') or host+':'+uidvalidity+':'+uid.decode()),'from':str(message.get('From','')),'subject':str(message.get('Subject','')),'date':str(message.get('Date','')),'body_snippet':text_of(message)}});count+=1;latest=max(latest,int(uid))
   emit({'type':'completed','count':count,'cursor':{'lastUID':latest,'uidValidity':uidvalidity},'moreAvailable':len(uids)>maximum})
  finally:
   try:m.logout()
   except Exception:pass
 else:
  token=secret['access_token'];since=cursor.get('since') or (dt.datetime.now(dt.timezone.utc)-dt.timedelta(days=days)).isoformat();since=max(since,(dt.datetime.now(dt.timezone.utc)-dt.timedelta(days=days)).isoformat())
  if provider=='gmail':
   base='https://gmail.googleapis.com/gmail/v1/users/me/';url=base+'messages?'+urllib.parse.urlencode({'q':'in:inbox after:'+str(int(dt.datetime.fromisoformat(since.replace('Z','+00:00')).timestamp())),'maxResults':min(100,maximum)})
  elif provider in ('outlook','microsoft365'):
   url='https://graph.microsoft.com/v1.0/me/mailFolders/inbox/messages?'+urllib.parse.urlencode({'$filter':'receivedDateTime ge '+since,'$select':'id,internetMessageId,from,subject,receivedDateTime,bodyPreview,body','$top':min(100,maximum),'$orderby':'receivedDateTime desc'})
  else:raise ValueError('Unsupported provider')
  if mode=='test':
   check=base+'profile' if provider=='gmail' else 'https://graph.microsoft.com/v1.0/me/mailFolders/inbox/messages?$top=1&$select=id';fetch(check,token,provider);emit({'type':'tested','readOnly':True});return
  started=dt.datetime.fromisoformat(cursor['scanStartedAt']) if cursor.get('nextURL') and cursor.get('scanStartedAt') else dt.datetime.now(dt.timezone.utc);url=cursor.get('nextURL') or url;pages=0
  while url and pages<20 and count<maximum:
   data=fetch(url,token,provider);pages+=1
   if provider=='gmail':
    for row in data.get('messages',[]):
     mid=row.get('id','')
     if not re.fullmatch(r'[A-Za-z0-9_-]{1,256}',mid):raise ValueError('Invalid message identifier')
     detail=fetch(base+'messages/'+mid+'?format=full',token,provider);headers={h['name'].lower():h['value'] for h in detail.get('payload',{}).get('headers',[])}
     emit({'type':'message','message':{'message_id':headers.get('message-id',mid),'from':headers.get('from',''),'subject':headers.get('subject',''),'date':headers.get('date',''),'body_snippet':gmail_body(detail.get('payload',{}))}});count+=1
     if count>=maximum:break
    page=data.get('nextPageToken');url=base+'messages?'+urllib.parse.urlencode({'q':'in:inbox after:'+str(int(dt.datetime.fromisoformat(since.replace('Z','+00:00')).timestamp())),'maxResults':min(100,maximum),'pageToken':page}) if page else None
   else:
    for row in data.get('value',[]):
     body=row.get('body',{});text=clean_html(body.get('content','')) if body.get('contentType','').lower()=='html' else body.get('content',row.get('bodyPreview',''))[:4000]
     emit({'type':'message','message':{'message_id':row.get('internetMessageId',row['id']),'from':row.get('from',{}).get('emailAddress',{}).get('address',''),'subject':row.get('subject',''),'date':row.get('receivedDateTime'),'body_snippet':text}});count+=1
     if count>=maximum:break
    url=data.get('@odata.nextLink')
  # Keep an overlap after a complete bounded scan. If capped, retain the prior cursor.
  capped=bool(url) or count>=maximum
  emit({'type':'completed','count':count,'cursor':{'since':since,'nextURL':url,'scanStartedAt':started.isoformat()} if capped and url else cursor if capped else {'since':(started-dt.timedelta(days=1)).isoformat()},'moreAvailable':capped})
def main():
 # A crashed or closed native parent must not leave a mailbox worker alive.
 import os,threading,time
 parent=os.getppid()
 def guard_parent():
  while True:
   time.sleep(.5)
   if os.getppid()!=parent:os._exit(125)
 threading.Thread(target=guard_parent,daemon=True).start()
 try:
  raw=sys.stdin.buffer.read(1024*1024+1)
  if len(raw)>1024*1024:raise ValueError('Input exceeds safety limit')
  request=json.loads(raw);run(request['account'],request['secret'],request.get('mode','sync'))
 except (imaplib.IMAP4.error,KeyError):emit({'type':'error','code':'authentication','message':'Authentication failed or expired. Reconnect using the provider account settings.'});return 2
 except urllib.error.HTTPError as error:
  emit({'type':'error','code':'authentication' if error.code in (401,403) else 'rate-limit' if error.code==429 else 'network','message':'Provider denied read-only access. Reconnect or check administrator consent.' if error.code in (401,403) else 'Provider rate limit reached; wait before syncing again.' if error.code==429 else 'Email provider request failed. Retry later.'});return 2
 except (socket.timeout,TimeoutError,ssl.SSLError,ConnectionError,urllib.error.URLError,OSError):emit({'type':'error','code':'network','message':'Encrypted connection failed or timed out. Check connectivity and provider settings.'});return 2
 except Exception:emit({'type':'error','code':'configuration','message':'Email configuration or response is invalid. Review account settings; credentials were not logged.'});return 2
 return 0
if __name__=='__main__':sys.exit(main())
