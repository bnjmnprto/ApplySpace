"""Small authored document fixtures. Synthetic data only; never parses or alters user materials."""
from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from xml.sax.saxutils import escape
import json,sys,hashlib
root=Path(sys.argv[1]);marker=json.loads((root/'local/workspace.json').read_text())
if marker.get('demo') is not True:raise SystemExit('Synthetic workspace required')
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def docx(path,lines):
 with ZipFile(path,'w',ZIP_DEFLATED) as z:
  z.writestr('[Content_Types].xml','<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>')
  z.writestr('_rels/.rels','<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>')
  paragraphs=''.join('<w:p><w:r><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial"/><w:sz w:val="22"/></w:rPr><w:t xml:space="preserve">'+escape(line)+'</w:t></w:r></w:p>' for line in lines)
  z.writestr('word/document.xml','<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>'+paragraphs+'<w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440"/></w:sectPr></w:body></w:document>')
def pdf(path,lines):
 literal=lambda x:x.replace('\\','\\\\').replace('(','\\(').replace(')','\\)')
 stream='BT /F1 11 Tf 72 720 Td 22 TL '+' '.join('('+literal(line)+') Tj T*' for line in lines)+' ET'
 objects=[b'<< /Type /Catalog /Pages 2 0 R >>',b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',b'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',b'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',f'<< /Length {len(stream.encode())} >>\nstream\n{stream}\nendstream'.encode()]
 data=b'%PDF-1.4\n';offsets=[0]
 for i,obj in enumerate(objects,1):offsets.append(len(data));data+=f'{i} 0 obj\n'.encode()+obj+b'\nendobj\n'
 start=len(data);data+=f'xref\n0 {len(objects)+1}\n0000000000 65535 f \n'.encode()+b''.join(f'{o:010d} 00000 n \n'.encode() for o in offsets[1:])+f'trailer\n<< /Size {len(objects)+1} /Root 1 0 R >>\nstartxref\n{start}\n%%EOF\n'.encode();path.write_bytes(data)
job=json.loads((root/'local/app/opportunities.json').read_text())[0];jobid=hashlib.sha1(job['url'].encode()).hexdigest()[:12];documents=[];registry={'version':2,'source':'Synthetic demonstration source documents, not personal records'}
for kind in ['resume','cover']:
 lines=['SYNTHETIC DEMONSTRATION - DO NOT SUBMIT','Taylor Morgan','taylor@example.org','']
 lines+=['Master student; expected graduation December 2027.','Skills: Python, SQL, Statistics.','Independent project: public transit delay analysis.','No professional employment is claimed.'] if kind=='resume' else ['Dear Hiring Team,','I am a master student interested in a data-focused internship.','My independent project examined public transit delays using Python and SQL.','I would welcome a discussion about this work.','Sincerely,','Taylor Morgan']
 master=root/'documents'/('Demo-'+kind);docx(master.with_suffix('.docx'),lines);pdf(master.with_suffix('.pdf'),lines)
 registry[kind]={ext:str(master.with_suffix('.'+ext).relative_to(root)) for ext in ['docx','pdf']};registry[kind].update({ext+'Hash':sha(master.with_suffix('.'+ext)) for ext in ['docx','pdf']})
 folder=root/'output/demo-materials';folder.mkdir(parents=True,exist_ok=True);current=folder/('Demo-'+kind);tailored=lines[:4]+['Target: Data Science Intern at Northstar Labs']+lines[4:];docx(current.with_suffix('.docx'),tailored);pdf(current.with_suffix('.pdf'),tailored)
 relative=lambda p:str(p.relative_to(root));documents.append({'id':'demo-'+kind,'jobId':jobid,'company':job['company'],'title':job['title'],'url':job['url'],'reportNum':'001','kind':kind,'mode':'conservative','revision':1,'status':'draft','sample':True,'restored':False,'masterDocx':relative(master.with_suffix('.docx')),'masterPdf':relative(master.with_suffix('.pdf')),'masterHash':sha(master.with_suffix('.docx')),'docx':relative(current.with_suffix('.docx')),'pdf':relative(current.with_suffix('.pdf')),'pages':1,'docxHash':sha(current.with_suffix('.docx')),'sourceDocxHash':sha(current.with_suffix('.docx')),'pdfHash':sha(current.with_suffix('.pdf')),'changes':[{'label':'Target role','before':'','after':'Target: Data Science Intern at Northstar Labs','reason':'Synthetic target identity only; no candidate qualification changed.','segments':[{'text':'Target: Data Science Intern at Northstar Labs','kind':'added'}]}],'history':[]})
(root/'local/app/master-registry.json').write_text(json.dumps(registry,indent=2));(root/'local/app/documents.json').write_text(json.dumps({'documents':documents,'mode':'conservative','bulkPaused':True},indent=2))
print(json.dumps({'synthetic':True,'documents':len(documents),'approved':False}))
