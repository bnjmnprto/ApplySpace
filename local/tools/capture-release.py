"""Capture only window IDs explicitly reported by ApplySpace's own diagnostic mode."""
from pathlib import Path
import subprocess,json,time,sys,os,signal
app=Path(sys.argv[1]);folder=Path(sys.argv[2]);width,height=int(sys.argv[3]),int(sys.argv[4]);folder.mkdir(parents=True,exist_ok=True)
for p in ['capture-manifest.json','capture-request.json','capture-ack.json']:
 if (folder/p).exists():(folder/p).unlink()
args=['open','-n','-a',str(app),'--args','--capture-ui',str(folder),'--capture-external','--capture-width',str(width),'--capture-height',str(height)]
if len(sys.argv)>5:args+=['--workspace',sys.argv[5]]
if len(sys.argv)>6:args+=sys.argv[6:]
subprocess.run(args,check=True)
seen=set();measurements=[];start=time.monotonic()
while not (folder/'capture-manifest.json').exists():
 if time.monotonic()-start>240:raise RuntimeError('Native capture did not finish')
 try:r=json.loads((folder/'capture-request.json').read_text())
 except (FileNotFoundError,json.JSONDecodeError):time.sleep(.08);continue
 if r['sequence'] in seen:time.sleep(.05);continue
 assert r['nativeToolbar'] and r['pid']>0
 if r['page'] in ['interview-center','application-calendar','skills-intelligence','employers','documents','intelligence']:time.sleep(3)
 target=folder/(r['page']+'.png');subprocess.run(['/usr/sbin/screencapture','-x','-o','-l',str(r['windowId']),str(target)],check=True)
 measurements.append(r);seen.add(r['sequence']);(folder/'capture-ack.json').write_text(json.dumps({'sequence':r['sequence']}));print(r['page'],r['windowWidth'],r['windowHeight'],r['toolbarChromePoints'],flush=True)
(folder/'layout-measurements.json').write_text(json.dumps(measurements,indent=2));print('Actual native screenshots:',len(measurements))
