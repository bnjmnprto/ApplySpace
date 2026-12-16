import sys,json,re,zipfile,hashlib,difflib,unicodedata,os,importlib.util
from pathlib import Path
from lxml import etree as E
from pypdf import PdfReader
W={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
def word(path):
 with zipfile.ZipFile(path) as z:return E.fromstring(z.read('word/document.xml'),E.XMLParser(resolve_entities=False,no_network=True))
def text(root):return '\n'.join(''.join((n.text or '') if n.tag.endswith('}t') else ' ' for n in p.xpath('.//w:t | .//w:tab | .//w:br',namespaces=W)) for p in root.xpath('//w:body/w:p',namespaces=W))
def norm(value):
 value=re.sub(r'(?<=\w)-\s+(?=\w)','-',unicodedata.normalize('NFKC',value))
 return re.findall(r'[a-z0-9]+',value.lower())
def audit(plan):
 doc=plan['document'];root=word(doc['docx']);master=word(plan['master']);wt=text(root);mt=text(master);pdf=PdfReader(doc['pdf']);pt='\n'.join(p.extract_text() or '' for p in pdf.pages);cv=plan['cv'];job=plan.get('job') or {};checks=[]
 def check(label,status,detail):checks.append({'label':label,'status':status,'detail':detail})
 tokens,printed=norm(wt),norm(pt);equal=tokens==printed;ratio=difflib.SequenceMatcher(a=tokens,b=printed,autojunk=False).ratio()
 check('PDF and DOCX content','pass' if equal else 'error',f'Normalized ordered word and number agreement: {ratio:.4f}. PDF extraction can require manual inspection when ordering differs.')
 drift=[]
 for q in ['//w:pPr','//w:rPr','//w:sectPr','//w:hyperlink/@*']:
  def values(r):return sorted(E.tostring(n,method='c14n') if hasattr(n,'tag') else str(n).encode() for n in r.xpath(q,namespaces=W))
  if values(root)!=values(master):drift.append({'//w:pPr':'paragraph layout','//w:rPr':'text styling','//w:sectPr':'page layout','//w:hyperlink/@*':'hyperlink destinations'}[q])
 check('Original formatting and hyperlinks','error' if drift else 'pass','Formatting properties differ: '+', '.join(drift) if drift else 'Run, paragraph, section and hyperlink properties match the active master.')
 page_limit=len(PdfReader(doc['masterPdf']).pages) if os.environ.get('APPLYSPACE_PORTABLE')=='1' and doc.get('masterPdf') else 2 if doc['kind']=='resume' else 1
 check('Page count','pass' if 1<=len(pdf.pages)<=page_limit else 'error',str(len(pdf.pages))+' pages; no automatic shrinking or template reconstruction.')
 fonts=set()
 for p in pdf.pages:
  for f in p['/Resources'].get('/Font',{}).get_object().values():fonts.add(str(f.get_object().get('/BaseFont','')))
 if os.environ.get('APPLYSPACE_PORTABLE')=='1':
  spec=importlib.util.spec_from_file_location('source_fonts',Path(__file__).with_name('source-fonts.py'));source_fonts=importlib.util.module_from_spec(spec);spec.loader.exec_module(source_fonts)
  valid=source_fonts.matching_fonts(source_fonts.required_fonts(plan['master']),fonts)
  check('PDF typography','pass' if valid else 'error','Rendered font families match the established source fonts.' if valid else 'Rendered font differs from the source; install the source fonts and review before approval.')
 else:
  check('PDF typography','pass' if fonts and all('TimesNewRoman' in f or 'OpenSymbol' in f for f in fonts) else 'error','Original Times New Roman typography is retained.' if fonts and all('TimesNewRoman' in f or 'OpenSymbol' in f for f in fonts) else 'PDF typography differs from the original; inspect fonts before approval.')
 for key in ['full_name','email','phone']:
  value=plan['candidate'].get(key)
  if value and ''.join(norm(value)) in ''.join(norm(mt)):check('Contact '+{'full_name':'name','email':'email','phone':'phone'}[key],'pass' if ''.join(norm(value)) in ''.join(norm(wt)) else 'error','Compared against the verified profile.')
 if doc['kind']=='cover':
  for key in ['company','title']:
   value=job.get(key)
   check('Employer '+key,'pass' if value and ' '.join(norm(value)) in ' '.join(norm(wt)) else 'error','Compared against this exact application identity; no company-name guessing.')
 master_numbers=set(re.findall(r'\b\d[\d,.%]*\b',mt+'\n'+cv));novel=set(re.findall(r'\b\d[\d,.%]*\b',wt))-master_numbers-set(re.findall(r'\b\d[\d,.%]*\b',job.get('title','')))
 check('Unsupported numeric claims','error' if novel else 'pass','Not found in the authoritative master or verified CV: '+', '.join(sorted(novel)) if novel else 'All numeric tokens are present in the master, verified CV or exact role title. This does not prove every narrative claim.')
 suspicious=[x for x in ['as an ai','delve into','uniquely positioned','perfect candidate','guarantee success','synergistic','leverage my extensive expertise'] if x in wt.lower() and x not in mt.lower()]
 check('Natural language and AI-style phrasing','warning' if suspicious else 'pass','Review added phrases: '+', '.join(suspicious) if suspicious else 'No flagged stock phrases added. Professional voice still requires candidate judgment.')
 words=norm(wt);counts={w:words.count(w) for w in set(words) if len(w)>5};stuff=[w for w,n in counts.items() if n>=12 and n>norm(mt).count(w)+6]
 check('Keyword stuffing','warning' if stuff else 'pass','Repeated terms to review: '+', '.join(stuff) if stuff else 'No excessive new repeated terms detected.')
 check('Job-description comparison','pass' if plan.get('jd') else 'warning','Captured posting available for exact role review.' if plan.get('jd') else 'No captured posting; qualification relevance must be checked against the original employer source.')
 check('Factual narrative review','warning' if doc.get('changes') and any(c.get('reason','').startswith(('Edited in Word','User-edited Word')) for c in doc['changes']) else 'pass','User-edited prose needs manual factual review; numeric checks do not prove all statements.' if doc.get('changes') and any(c.get('reason','').startswith(('Edited in Word','User-edited Word')) for c in doc['changes']) else 'Template-based changes retain source paragraphs; inspect every substantive change.')
 check('ATS text readability',('pass' if len(tokens)>100 and len(printed)>100 else 'warning' if tokens and printed else 'error') if os.environ.get('APPLYSPACE_PORTABLE')=='1' else 'pass' if len(tokens)>100 and len(printed)>100 else 'error','Extractable text is present; no universal ATS acceptance claim.')
 return {'checks':checks,'text':wt,'masterText':mt,'status':'blocked' if any(c['status']=='error' for c in checks) else 'review' if any(c['status']=='warning' for c in checks) else 'passed','pages':len(pdf.pages)}
if __name__=='__main__':print(json.dumps(audit(json.load(sys.stdin))))
