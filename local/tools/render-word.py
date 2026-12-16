"""Independent renderer adapter. LibreOffice is a separately installed optional dependency.
No proprietary development skill or renderer is copied into the application.
"""
import argparse,subprocess,tempfile,pathlib,os,shutil,zipfile,xml.etree.ElementTree as ET
p=argparse.ArgumentParser();p.add_argument('document');p.add_argument('--output_dir',required=True);p.add_argument('--emit_pdf',action='store_true');a=p.parse_args()
source=pathlib.Path(a.document).resolve();out=pathlib.Path(a.output_dir).resolve();out.mkdir(parents=True,exist_ok=True)
with zipfile.ZipFile(source) as package:
 if len(package.infolist())>2000 or sum(i.file_size for i in package.infolist())>40*1024*1024:raise SystemExit('Word package exceeds the parsing limit')
 for name in package.namelist():
  if 'vbaproject' in name.lower():raise SystemExit('Active macro content is not supported')
  if name.endswith('.rels'):
   for relation in ET.fromstring(package.read(name)):
    if relation.get('TargetMode')=='External' and not relation.get('Type','').endswith('/hyperlink'):raise SystemExit('External active document resources are refused; preserve a self-contained source document')
 if any(word in package.read('word/document.xml').upper() for word in [b'INCLUDETEXT',b'INCLUDEPICTURE',b'DDEAUTO']):raise SystemExit('Active external Word fields require manual removal before rendering')
choices=[os.environ.get('APPLYSPACE_LIBREOFFICE'),'/Applications/LibreOffice.app/Contents/MacOS/soffice',str(pathlib.Path.home()/'Applications/LibreOffice.app/Contents/MacOS/soffice')]
binary=next((x for x in choices if x and pathlib.Path(x).is_file()),None)
if not binary:raise SystemExit('Install LibreOffice to enable PDF rendering. Existing documents and approvals were preserved.')
with tempfile.TemporaryDirectory(prefix='applyspace-word-') as profile:
 result=subprocess.run([binary,'-env:UserInstallation='+pathlib.Path(profile).as_uri(),'--headless','--convert-to','pdf','--outdir',str(out),str(source)],capture_output=True,timeout=100)
 if result.returncode or not (out/(source.stem+'.pdf')).is_file():raise SystemExit('Word PDF rendering failed; original and draft were preserved.')
