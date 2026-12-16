import importlib.util, pathlib, unittest, io, contextlib, json, ssl
spec=importlib.util.spec_from_file_location('transport',pathlib.Path(__file__).with_name('transport.py'));t=importlib.util.module_from_spec(spec);spec.loader.exec_module(t)
class IMAP:
 commands=[]
 def __init__(self,*args,**kw):self.commands.append(('connect',args,kw));assert isinstance(kw['ssl_context'],ssl.SSLContext)
 def login(self,*args):self.commands.append(('login',))
 def select(self,box,readonly):self.commands.append(('select',box,readonly));return 'OK',[]
 def response(self,key):return key,[b'7']
 def uid(self,cmd,*args):
  self.commands.append((cmd,*args))
  if cmd=='SEARCH':return 'OK',[b'1 2 3 4']
  return 'OK',[(b'BODY',b'Message-ID: <fixture>\r\nFrom: careers@example.org\r\nSubject: Synthetic interview\r\n\r\nPlease schedule your interview.')]
 def logout(self):self.commands.append(('logout',))
def capture(account,mode='sync',**kwargs):
 output=io.StringIO()
 with contextlib.redirect_stdout(output):t.run(account,{'password':'fixture-only','access_token':'fixture-only'},mode,**kwargs)
 return [json.loads(s) for s in output.getvalue().splitlines()]
class Checks(unittest.TestCase):
 def test_imap_readonly_checkpoint(self):
  IMAP.commands=[];a={'provider':'yahoo','address':'fixture@example.org','maxMessages':2,'cursor':{'uidValidity':'7','lastUID':'1'}}
  out=capture(a,imap_factory=IMAP);self.assertEqual(out[-1]['cursor'],{'lastUID':3,'uidValidity':'7'});self.assertTrue(out[-1]['moreAvailable']);self.assertEqual(out[-1]['count'],2)
  self.assertIn(('select','INBOX',True),IMAP.commands)
  for c in IMAP.commands:
   if c[0]=='FETCH':self.assertIn('BODY.PEEK',c[-1])
  self.assertFalse(any(c[0] in ('STORE','APPEND','EXPUNGE','CLOSE','COPY','MOVE') for c in IMAP.commands))
 def test_connection_does_not_fetch(self):
  IMAP.commands=[];out=capture({'provider':'icloud','address':'fixture@example.org'},'test',imap_factory=IMAP);self.assertEqual(out,[{'type':'tested','readOnly':True}]);self.assertFalse(any(c[0] in ('SEARCH','FETCH') for c in IMAP.commands))
 def test_api_boundary(self):
  for url in ['http://gmail.googleapis.com/gmail/v1/users/me/messages','https://attacker.invalid/gmail/v1/users/me/messages','https://graph.microsoft.com/v1.0/users/other/messages','https://user:pass@graph.microsoft.com/v1.0/me/messages']:
   with self.assertRaises(ValueError):t.safe_get(url,'fixture','outlook')
 def test_uid_reset(self):
  out=capture({'provider':'imap','host':'imap.example.org','address':'fixture@example.org','cursor':{'uidValidity':'6','lastUID':'99'}},imap_factory=IMAP);self.assertEqual(out[-1]['count'],4)
 def test_gmail_bounded_pages_resume(self):
  calls=[]
  def fetch(url,*_):
   calls.append(url)
   if '?format=full' in url:return {'payload':{'headers':[]}}
   return {'messages':[{'id':'fixture1'},{'id':'fixture2'}],'nextPageToken':'fixture-page'}
  out=capture({'provider':'gmail','maxMessages':2},fetch=fetch);self.assertIn('in%3Ainbox',calls[0]);self.assertIn('pageToken=fixture-page',out[-1]['cursor']['nextURL']);self.assertTrue(out[-1]['moreAvailable'])
 def test_malformed_host_refused(self):
  with self.assertRaises(ValueError):capture({'provider':'imap','host':'$(touch /tmp/no)','address':'fixture@example.org'},imap_factory=IMAP)
 def test_mutating_protocol_commands_refused(self):
  obj=object.__new__(t.ReadOnlyTransport)
  for command in ['STORE','APPEND','COPY','MOVE','EXPUNGE','CLOSE','DELETE','RENAME']:
   with self.assertRaises(t.ReadOnlyViolation):obj._command(command)
if __name__=='__main__':unittest.main(verbosity=2)
