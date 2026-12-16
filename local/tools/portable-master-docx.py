"""Template-neutral Word preservation. Only explicit role/employer placeholders are filled.
Unknown layouts are copied intact; they are never forced into another candidate's template.
"""
import json,sys,zipfile,hashlib,shutil,difflib,re
from pathlib import Path
from lxml import etree as E
NS={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
def package(path):
 with zipfile.ZipFile(path) as z:
  if len(z.infolist())>2000 or sum(i.file_size for i in z.infolist())>40*1024*1024:raise ValueError('Word package exceeds the parsing safety limit')
  return {i.filename:(i,z.read(i.filename)) for i in z.infolist()}
def xml(parts):return E.fromstring(parts['word/document.xml'][1],E.XMLParser(resolve_entities=False,no_network=True))
def text(p):return ''.join(p.xpath('.//w:t/text()',namespaces=NS))
def segments(a,b):
 out=[];aa=re.findall(r'\s+|\S+',a);bb=re.findall(r'\s+|\S+',b)
 for op,i,j,k,l in difflib.SequenceMatcher(a=aa,b=bb,autojunk=False).get_opcodes():
  if op=='equal':out.append({'text':''.join(aa[i:j]),'kind':'equal'})
  else:
   if op in ['delete','replace']:out.append({'text':''.join(aa[i:j]),'kind':'removed'})
   if op in ['insert','replace']:out.append({'text':''.join(bb[k:l]),'kind':'added'})
 return out
def diff(master,custom):
 a=[text(p) for p in xml(package(master)).xpath('//w:body/w:p',namespaces=NS)];b=[text(p) for p in xml(package(custom)).xpath('//w:body/w:p',namespaces=NS)];changes=[]
 for op,i,j,k,l in difflib.SequenceMatcher(a=a,b=b,autojunk=False).get_opcodes():
  if op!='equal':
   before='\n'.join(a[i:j]);after='\n'.join(b[k:l]);changes.append({'label':'Word revision','before':before,'after':after,'reason':'User-edited Word content; review exact changes.','segments':segments(before,after)})
 return changes
def replace(p,old,new):
 value=text(p)
 if value.count(old)!=1:raise ValueError('Ambiguous template placeholder')
 start=value.index(old);end=start+len(old);offset=0;inserted=False
 for node in p.xpath('.//w:t',namespaces=NS):
  before=node.text or '';left=offset;right=offset+len(before);offset=right
  if right<=start or left>=end:continue
  prefix=before[:max(0,start-left)] if start>=left else '';suffix=before[max(0,end-left):] if end<=right else ''
  node.text=prefix+(new if not inserted else '')+suffix;inserted=True
  if node.text[:1].isspace() or node.text[-1:].isspace():node.set('{http://www.w3.org/XML/1998/namespace}space','preserve')
 if text(p)!=value.replace(old,new,1):raise ValueError('Template-preserving replacement failed')
def build(plan):
 src=Path(plan['master']);dst=Path(plan['output'])
 if hashlib.sha256(src.read_bytes()).hexdigest()!=plan['masterHash']:raise ValueError('Master changed; generation refused')
 if plan['mode'] not in ['original','conservative','targeted'] or plan['kind'] not in ['resume','cover']:raise ValueError('Unsupported document mode or kind')
 dst.parent.mkdir(parents=True,exist_ok=True)
 if plan['mode']=='original' or plan.get('restore'):shutil.copy2(src,dst);return {'changes':[],'exactMasterCopy':True}
 parts=package(src);root=xml(parts);changes=[]
 for p in root.xpath('//w:p',namespaces=NS):
  for old,key in [('{{EMPLOYER}}','company'),('{{ROLE}}','title')]:
   if old not in text(p):continue
   value=str(plan.get(key,''))
   if not value or len(value)>220 or any(c in value for c in '\n\r\t{}'):raise ValueError('Invalid verified application identity')
   before=text(p);replace(p,old,value);after=text(p);changes.append({'label':'Explicit '+key+' placeholder','before':before,'after':after,'reason':'Filled an explicit source-template placeholder; no candidate qualification changed.','segments':segments(before,after)})
 if not changes:shutil.copy2(src,dst);return {'changes':[],'exactMasterCopy':True,'note':'Source wording and layout retained. No placeholder-based adjustment was applicable; manual review remains required.'}
 parts['word/document.xml']=(parts['word/document.xml'][0],E.tostring(root,encoding='UTF-8',xml_declaration=True,standalone=True))
 with zipfile.ZipFile(dst,'w') as z:
  for info,data in parts.values():z.writestr(info,data)
 with zipfile.ZipFile(src) as a,zipfile.ZipFile(dst) as b:
  if a.namelist()!=b.namelist() or any(a.read(n)!=b.read(n) for n in a.namelist() if n!='word/document.xml'):raise ValueError('Package relationships or styles changed')
 return {'changes':changes,'exactMasterCopy':False}
if __name__=='__main__':
 p=json.loads(Path(sys.argv[1]).read_text());print(json.dumps({'changes':diff(p['master'],p['output'])} if p.get('action')=='diff' else build(p)))
