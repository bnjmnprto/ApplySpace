from pathlib import Path
import shutil,subprocess,plistlib,os,json,hashlib,zipfile
ROOT=Path(__file__).resolve().parents[2];STAGE=Path.home()/'Library/Application Support/ApplySpace/ReleaseStaging-1.0';DELIVERY=Path.home()/'Desktop/ApplySpace 1.0 — Production & Portfolio Release';RUNTIME=ROOT/'local/release-assets/Runtime'
def run(args,**kw):
 result=subprocess.run([str(x) for x in args],capture_output=True,text=True,**kw)
 if result.returncode:raise RuntimeError(result.stderr or result.stdout)
 return result
def runtime():
 if RUNTIME.exists():return
 RUNTIME.mkdir(parents=True);shutil.copy2(shutil.which('node'),RUNTIME/'node')
 original=Path.home()/'.cache/codex-runtimes/codex-primary-runtime/dependencies/python';dest=RUNTIME/'python'
 (dest/'bin').mkdir(parents=True);shutil.copy2(original/'bin/python3.12',dest/'bin/python3.12');(dest/'bin/python3').symlink_to('python3.12')
 shutil.copytree(original/'lib/python3.12',dest/'lib/python3.12',ignore=shutil.ignore_patterns('site-packages','__pycache__','*.pyc','test','tests','idlelib','ensurepip','turtledemo'))
 shutil.copy2(original/'lib/libpython3.12.dylib',dest/'lib/libpython3.12.dylib')
 site=dest/'lib/python3.12/site-packages';site.mkdir()
 for name in ['lxml','lxml-6.1.1.dist-info','pypdf','pypdf-6.21.4.dist-info']:
  shutil.copytree(original/'lib/python3.12/site-packages'/name,site/name,ignore=shutil.ignore_patterns('__pycache__','*.pyc'))
 run([dest/'bin/python3','-I','-B','-c','import ssl,lxml,pypdf;print("Bundled Python imports passed")'])
def sign(app):
 for key in ['com.apple.FinderInfo','com.apple.ResourceFork']:
  subprocess.run(['/usr/bin/xattr','-dr',key,str(app)],capture_output=True)
 for p in app.rglob('*'):
  if p.is_file() and not p.is_symlink():
   with p.open('rb') as f:magic=f.read(4)
   if magic in [b'\xcf\xfa\xed\xfe',b'\xfe\xed\xfa\xcf',b'\xca\xfe\xba\xbe',b'\xbe\xba\xfe\xca']:run(['codesign','--force','--sign','-',p])
 subprocess.run(['/usr/bin/xattr','-d','com.apple.FinderInfo',str(app)],capture_output=True)
 run(['codesign','--force','--sign','-',app]);run(['codesign','--verify','--deep','--strict',app])
def main():
 DELIVERY.mkdir(parents=True,exist_ok=True);runtime()
 for name,demo in [('ApplySpace Beta.app',False),('ApplySpace Demo.app',True),('ApplySpace Monitor.app',False)]:
  app=STAGE/'Apps'/name
  app.parent.mkdir(parents=True,exist_ok=True)
  if app.exists():shutil.rmtree(app)
  shutil.copytree(ROOT/('local/monitor/ApplySpace Monitor.app' if name=='ApplySpace Monitor.app' else 'local/app/build/ApplySpace.app'),app)
  info=app/'Contents/Info.plist';v=plistlib.loads(info.read_bytes());v.update(CFBundleName=name[:-4],CFBundleDisplayName=name[:-4],CFBundleIdentifier='com.benjaminprieto.applyspace.'+('demo' if demo else 'beta.monitor' if name=='ApplySpace Monitor.app' else 'beta'),ApplySpacePortable=True,ApplySpaceDemo=demo,CFBundleShortVersionString='1.0.0-beta.3',CFBundleVersion='10003');info.write_bytes(plistlib.dumps(v))
  resources=app/'Contents/Resources';shutil.copytree(RUNTIME,resources/'Runtime',symlinks=True,ignore=shutil.ignore_patterns('__pycache__','*.pyc'));shutil.copytree(STAGE/'Engine',resources/'Engine',symlinks=True)
  if demo:
   engine=resources/'Engine';marker=engine/'local/workspace.json';v=json.loads(marker.read_text());v['demo']=True;marker.write_text(json.dumps(v));run([RUNTIME/'node',engine/'local/tools/workspace-initialize.mjs',engine,'--demo','--reset-demo'],env={**os.environ,'CAREER_OPS_ROOT':str(engine)})
   run([RUNTIME/'node',engine/'local/tools/app-data.mjs','--write','--local-only'],cwd=engine,env={**os.environ,'CAREER_OPS_ROOT':str(engine),'APPLYSPACE_PYTHON':str(RUNTIME/'python/bin/python3')})
   raw=engine/'local/app/data.json';v=json.loads(raw.read_text());v['root']='__APPLYSPACE_WORKSPACE__';raw.write_text(json.dumps(v).replace(str(engine),'__APPLYSPACE_WORKSPACE__'))
  shutil.copytree(ROOT/'local/release-assets/licenses',resources/'Licenses')
  sign(app)
  delivered=DELIVERY/name
  if delivered.exists():shutil.rmtree(delivered)
  # Desktop FileProvider may attach FinderInfo after every copy, invalidating strict
  # loose-bundle verification. Deliver the apps inside the verified read-only DMG.
 docs=DELIVERY/'Documentation';shutil.copytree(ROOT/'docs/applyspace/release',docs,dirs_exist_ok=True)
 shutil.copytree(ROOT/'local/release-assets/licenses',DELIVERY/'Licenses',dirs_exist_ok=True)
 source=DELIVERY/'applyspace-1.0-sanitized-source.zip'
 with zipfile.ZipFile(source,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
  for p in (STAGE/'applyspace').rglob('*'):
   if p.is_file():z.write(p,Path('applyspace')/p.relative_to(STAGE/'applyspace'))
 # Local-only install media. Signing/notarization is explicitly still a release gate.
 media=STAGE/'DMG';media.mkdir(exist_ok=True)
 for name in ['ApplySpace Beta.app','ApplySpace Demo.app','ApplySpace Monitor.app']:
  if (media/name).exists():shutil.rmtree(media/name)
  shutil.copytree(STAGE/'Apps'/name,media/name,symlinks=True)
  for key in ['com.apple.FinderInfo','com.apple.ResourceFork']:subprocess.run(['/usr/bin/xattr','-dr',key,str(media/name)],capture_output=True)
  run(['codesign','--verify','--deep','--strict',media/name])
 (media/'Applications').symlink_to('/Applications') if not (media/'Applications').exists() else None
 (media/'READ FIRST.txt').write_text('ApplySpace 1.0 engineering preview. Drag an app to Applications. This local preview is ad-hoc signed and not notarized; public installation is blocked pending legitimate Developer ID signing/notarization. Do not bypass macOS security. Beta uses a separate empty workspace; Demo uses synthetic data. See accompanying documentation.')
 dmg=DELIVERY/'ApplySpace-1.0-engineering-preview.dmg'
 if dmg.exists():dmg.unlink()
 run(['hdiutil','create','-volname','ApplySpace 1.0 Preview','-srcfolder',media,'-format','UDZO',dmg])
 files=[source,dmg];manifest={p.name:{'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'bytes':p.stat().st_size} for p in files};(DELIVERY/'SHA256.json').write_text(json.dumps(manifest,indent=2));print(json.dumps({'delivery':str(DELIVERY),'artifacts':manifest}))
if __name__=='__main__':main()
