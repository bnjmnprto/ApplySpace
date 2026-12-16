import unittest,tempfile,zipfile,json,subprocess,hashlib,sys,importlib.util
from pathlib import Path
from lxml import etree as E
spec=importlib.util.spec_from_file_location('fonts',Path(__file__).with_name('source-fonts.py'));fonts=importlib.util.module_from_spec(spec);spec.loader.exec_module(fonts)
class Checks(unittest.TestCase):
 def test_template_neutral_copy_placeholder_and_hash_refusal(self):
  with tempfile.TemporaryDirectory(prefix='applyspace neutral documents ') as folder:
   p=Path(folder);src=p/'source.docx';out=p/'draft.docx';plan=p/'plan.json'
   with zipfile.ZipFile(src,'w') as z:
    z.writestr('word/document.xml','<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial"/></w:rPr><w:t>Synthetic Candidate</w:t></w:r></w:p><w:p><w:r><w:t>Dear {{EMP</w:t></w:r><w:r><w:t>LOYER}},</w:t></w:r></w:p></w:body></w:document>');z.writestr('word/styles.xml','<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial"/></w:rPr></w:rPrDefault></w:docDefaults></w:styles>');z.writestr('word/_rels/document.xml.rels','preserved relationship fixture')
   base={'master':str(src),'output':str(out),'masterHash':hashlib.sha256(src.read_bytes()).hexdigest(),'mode':'original','kind':'cover','company':'Example & Co','title':'Data Analyst'}
   def run(value):plan.write_text(json.dumps(value));return subprocess.run([sys.executable,str(Path(__file__).with_name('portable-master-docx.py')),str(plan)],capture_output=True,text=True)
   self.assertEqual(run(base).returncode,0);self.assertEqual(src.read_bytes(),out.read_bytes());self.assertEqual(fonts.required_fonts(src),['Arial'])
   r=run({**base,'mode':'conservative'});self.assertEqual(r.returncode,0);self.assertEqual(len(json.loads(r.stdout)['changes']),1)
   with zipfile.ZipFile(src) as a,zipfile.ZipFile(out) as b:
    self.assertEqual(a.namelist(),b.namelist());self.assertEqual(a.read('word/styles.xml'),b.read('word/styles.xml'));self.assertEqual(a.read('word/_rels/document.xml.rels'),b.read('word/_rels/document.xml.rels'));root=E.fromstring(b.read('word/document.xml'));self.assertIn('Dear Example & Co,',''.join(root.xpath('//*[local-name()="t"]/text()')))
   self.assertNotEqual(run({**base,'masterHash':'0'*64}).returncode,0)
 def test_nonplaceholder_layout_is_not_forced_into_someone_elses_design(self):
  with tempfile.TemporaryDirectory() as folder:
   p=Path(folder);src=p/'master.docx';out=p/'copy.docx';plan=p/'plan.json'
   with zipfile.ZipFile(src,'w') as z:z.writestr('word/document.xml','<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:t>My original wording.</w:t></w:r></w:p></w:body></w:document>')
   plan.write_text(json.dumps({'master':str(src),'output':str(out),'masterHash':hashlib.sha256(src.read_bytes()).hexdigest(),'mode':'targeted','kind':'resume'}));r=subprocess.run([sys.executable,str(Path(__file__).with_name('portable-master-docx.py')),str(plan)],capture_output=True,text=True);self.assertEqual(r.returncode,0);self.assertEqual(src.read_bytes(),out.read_bytes());self.assertTrue(json.loads(r.stdout)['exactMasterCopy'])
if __name__=='__main__':unittest.main(verbosity=2)
