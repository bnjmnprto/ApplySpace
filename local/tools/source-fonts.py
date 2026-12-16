"""Resolve fonts of actual text runs; unknown fonts require review, never silent substitution."""
import sys,json,zipfile,re
from lxml import etree as E
W='http://schemas.openxmlformats.org/wordprocessingml/2006/main';A='http://schemas.openxmlformats.org/drawingml/2006/main';NS={'w':W,'a':A}
def required_fonts(path):
 with zipfile.ZipFile(path) as z:
  if len(z.infolist())>2000 or sum(i.file_size for i in z.infolist())>40*1024*1024:raise ValueError('Source package exceeds parsing limit')
  parse=lambda name:E.fromstring(z.read(name),E.XMLParser(resolve_entities=False,no_network=True)) if name in z.namelist() else None
  document=parse('word/document.xml');styles=parse('word/styles.xml');theme=parse('word/theme/theme1.xml');index={p.get('{'+W+'}styleId'):p for p in styles.findall('w:style',NS)} if styles is not None else {}
  def names(node):
   if node is None:return []
   result=[]
   for key in ['ascii','hAnsi']:
    value=node.get('{'+W+'}'+key)
    if not value:
     ref=node.get('{'+W+'}'+key+'Theme')
     if ref and theme is not None:
      family='majorFont' if ref.startswith('major') else 'minorFont';items=theme.xpath('//a:'+family+'/a:latin/@typeface',namespaces=NS);value=items[0] if items else None
    if value:result.append(value)
   return list(dict.fromkeys(result))
  defaults=names(styles.find('w:docDefaults/w:rPrDefault/w:rPr/w:rFonts',NS)) if styles is not None else []
  defaultStyle=next((k for k,v in index.items() if v.get('{'+W+'}type')=='paragraph' and v.get('{'+W+'}default')=='1'),None)
  def style_fonts(key,seen=None):
   seen=seen or set()
   if not key or key in seen:return defaults
   seen.add(key);node=index.get(key)
   if node is None:return defaults
   result=names(node.find('w:rPr/w:rFonts',NS))
   if result:return result
   parent=node.find('w:basedOn',NS);return style_fonts(parent.get('{'+W+'}val') if parent is not None else None,seen)
  found=set()
  parts=[document]+[parse(n) for n in z.namelist() if re.fullmatch(r'word/(?:header|footer)\d+\.xml',n)]
  for part in parts:
   if part is None:continue
   for p in part.xpath('//w:p',namespaces=NS):
    ps=p.find('w:pPr/w:pStyle',NS);base=style_fonts(ps.get('{'+W+'}val') if ps is not None else defaultStyle)
    for run in p.xpath('.//w:r[w:t]',namespaces=NS):
     if not ''.join(run.xpath('./w:t/text()',namespaces=NS)).strip():continue
     rs=run.find('w:rPr/w:rStyle',NS);font=names(run.find('w:rPr/w:rFonts',NS)) or (style_fonts(rs.get('{'+W+'}val')) if rs is not None else base)
     if not font:raise ValueError('A text-run font could not be established; explicitly style the source and review it')
     found.update(font)
  if not found:raise ValueError('No source text fonts were found')
  return sorted(found)
def matching_fonts(expected,actual):
 def norm(value):return re.sub(r'[^a-z0-9]','',re.sub(r'^/?[A-Z]{6}\+','',value).lower())
 suffixes={'','mt','ps','psmt','regular','bold','italic','bolditalic','boldmt','italicmt','bolditalicmt','psboldmt','psitalicmt','psbolditalicmt'}
 return bool(actual) and all(any(norm(font).startswith(norm(name)) and norm(font)[len(norm(name)):] in suffixes for name in expected) for font in actual)
if __name__=='__main__':print(json.dumps(required_fonts(sys.argv[1])))
