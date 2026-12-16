from pathlib import Path
import tempfile,subprocess,os,json,shutil,zipfile,hashlib,sys
ROOT=Path(__file__).resolve().parents[2];python=Path(os.environ.get('APPLYSPACE_PYTHON',sys.executable));office=Path(os.environ.get('APPLYSPACE_LIBREOFFICE') or shutil.which('soffice') or '/Applications/LibreOffice.app/Contents/MacOS/soffice')
if not office.exists():raise SystemExit('LibreOffice prerequisite unavailable; full portable rendering was not verified')
with tempfile.TemporaryDirectory(prefix='applyspace portable workflow ') as folder:
 root=Path(folder);(root/'local/tools').mkdir(parents=True);(root/'local/app').mkdir();(root/'documents').mkdir();(root/'config').mkdir()
 for name in ['portable-master-docx.py','source-fonts.py','render-word.py','quality-audit.py','demo-materials.py']:shutil.copy(ROOT/'local/tools'/name,root/'local/tools'/name)
 (root/'local/workspace.json').write_text('{"demo":true}')
 job={'id':'ab1234','url':'https://careers.example.org/REQ1000','company':'Northstar Labs','title':'Data Science Intern','remote':{'verdict':'eligible'},'reportNum':'001'}
 (root/'local/app/opportunities.json').write_text(json.dumps([{**job,'description':'Synthetic data science internship; Python and SQL.'}]))
 subprocess.run([str(python),str(root/'local/tools/demo-materials.py'),str(root)],check=True,capture_output=True)
 path=root/'documents/Demo-cover.docx'
 with zipfile.ZipFile(path) as z:parts={i.filename:(i,z.read(i.filename)) for i in z.infolist()}
 info,content=parts['word/document.xml'];content=content.replace(b'I am a master student interested in a data-focused internship.',b'I am applying for the {{ROLE}} position at {{EMPLOYER}}.');parts['word/document.xml']=(info,content)
 with zipfile.ZipFile(path,'w') as z:
  for info,content in parts.values():z.writestr(info,content)
 registry=json.loads((root/'local/app/master-registry.json').read_text())
 for kind in ['resume','cover']:
  registry[kind].pop('pdf',None);registry[kind].pop('pdfHash',None);registry[kind]['docxHash']=hashlib.sha256((root/registry[kind]['docx']).read_bytes()).hexdigest()
 (root/'local/app/master-registry.json').write_text(json.dumps(registry));(root/'local/app/documents.json').write_text('{"documents":[]}');(root/'local/app/preferences.json').write_text('{"mode":"on-demand","documentCustomization":"conservative","bulkDocumentsPaused":true}')
 (root/'config/profile.yml').write_text('candidate:\n  full_name: Taylor Morgan\n  email: taylor@example.org\ninternship_eligibility:\n  graduation_month: 2027-12\n');(root/'cv.md').write_text('Synthetic candidate. Master student, expected December 2027. Python, SQL, Statistics. Independent transit delay project. No professional employment claimed.')
 script='''import assert from 'node:assert/strict';import {readFileSync,appendFileSync} from 'node:fs';import {generateDocuments,approveDocument,documentSnapshot} from MODULE;import {buildUploadPlan} from UPLOAD;
 const docs=generateDocuments(JOB,{sample:true});assert.equal(docs.length,2);for(const d of docs){assert(d.docxHash&&d.pdfHash);approveDocument(d.id,d.docxHash+':'+d.pdfHash)}
 const approved=documentSnapshot();assert(approved.every(d=>d.approved));const plan=buildUploadPlan(ROOT,JOB.id);assert(plan.ready);assert.equal(plan.files.length,2);assert(plan.files.every(f=>f.format==='pdf'));appendFileSync(approved[0].docx,'edited');assert(!buildUploadPlan(ROOT,JOB.id).ready);console.log('PASS actual portable DOCX preservation, LibreOffice PDF rendering, exact content/font audit, explicit approval, one PDF per document and stale-edit upload refusal. Synthetic workspace only.');'''
 script=script.replace('MODULE',json.dumps((ROOT/'local/tools/document-packages.mjs').as_uri())).replace('UPLOAD',json.dumps((ROOT/'lib/approved-materials.mjs').as_uri())).replace('JOB',json.dumps(job)).replace('ROOT',json.dumps(str(root)))
 env={**os.environ,'CAREER_OPS_ROOT':str(root),'APPLYSPACE_PORTABLE':'1','APPLYSPACE_PYTHON':str(python),'APPLYSPACE_LIBREOFFICE':str(office)}
 result=subprocess.run(['node','--input-type=module','-e',script],cwd=root,env=env,text=True,capture_output=True,timeout=150)
 print(result.stdout);print(result.stderr if result.returncode else 'No real profile, account, employer or paid AI service was used.')
 if result.returncode:raise SystemExit(result.returncode)
