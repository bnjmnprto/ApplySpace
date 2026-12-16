import sys,json,tarfile,hashlib,os,time,shutil,gzip
from pathlib import Path,PurePosixPath
FIXED=['cv.md','portals.yml','article-digest.md','voice-dna.md','modes/_profile.md','modes/_custom.md','modes/_brief.md']
FOLDERS=['config','documents','reports','output','data','writing-samples','interview-prep','local/app','local/private','local/document-history','local/document-edits','local/mail-watch','local/email','local/profile-history','local/match-history']
def allowed(path):
 return path in FIXED or any(path==p or path.startswith(p+'/') for p in FOLDERS)
def skip(rel):return any(rel.startswith(x) for x in ['data/cache/','local/app/src/','local/app/build/','local/app/font-cache/']) or '.lock' in rel or rel.endswith('.tmp') or rel.endswith('.log') or rel in ['local/app/data.json','local/app/providers.json']
def files(root):
 found=[]
 for rel in FIXED:
  if (root/rel).is_file():found.append(root/rel)
 for folder in FOLDERS:
  base=root/folder
  if base.exists():found.extend(p for p in base.rglob('*') if p.is_file() and not p.is_symlink() and not skip(p.relative_to(root).as_posix()))
 return sorted(set(found))
def digest(data):return hashlib.sha256(data).hexdigest()
def verify(path):
 with gzip.open(path,'rb') as stream:
  while stream.read(1024*1024):pass
 with tarfile.open(path,'r:*') as archive:
  members=archive.getmembers(); names=[m.name for m in members]
  if len(names)!=len(set(names)) or len(names)>50000:raise ValueError('Duplicate or excessive backup entries')
  if any(not m.isfile() or m.name.startswith('/') or '..' in PurePosixPath(m.name).parts or '\\' in m.name for m in members):raise ValueError('Unsafe backup entry')
  metadata_name='APPLYSPACE-BACKUP.json' if 'APPLYSPACE-BACKUP.json' in names else 'VOCANTUM-BACKUP.json'
  meta=json.load(archive.extractfile(metadata_name))
  if meta.get('format')!=1 or sum(m.size for m in members)>4*1024**3:raise ValueError('Unsupported or oversized backup')
  if set(names)!={r['path'] for r in meta['files']}|{metadata_name}:raise ValueError('Unexpected backup members')
  for r in meta['files']:
   if not allowed(r['path']) or digest(archive.extractfile(r['path']).read())!=r['sha256']:raise ValueError('Backup integrity or path-policy failure: '+r['path'])
  return meta
def backup(root,folder):
 folder.mkdir(parents=True,exist_ok=True);os.chmod(folder,0o700);path=folder/('ApplySpace-'+time.strftime('%Y%m%d-%H%M%S')+'-'+str(time.time_ns()%1000000)+'.tgz'); records=[]
 with tarfile.open(path,'w:gz') as archive:
  for p in files(root):
   rel=p.relative_to(root).as_posix(); data=p.read_bytes(); records.append({'path':rel,'sha256':digest(data),'bytes':len(data)});archive.add(p,arcname=rel,recursive=False)
  meta={'format':1,'sourceRoot':str(root),'createdAt':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),'files':records};payload=json.dumps(meta).encode();import io
  info=tarfile.TarInfo('APPLYSPACE-BACKUP.json');info.size=len(payload);info.mode=0o600;archive.addfile(info,io.BytesIO(payload))
 os.chmod(path,0o600);verify(path);return {'path':str(path),'sha256':digest(path.read_bytes()),'files':len(records),'createdAt':meta['createdAt'],'verified':True}
def migrate(value,old,new):
 if isinstance(value,str) and (value==old or value.startswith(old+'/')):return new+value[len(old):]
 if isinstance(value,list):return [migrate(x,old,new) for x in value]
 if isinstance(value,dict):return {k:migrate(v,old,new) for k,v in value.items()}
 return value
def restore_files(root,path,confirmed):
 if not confirmed:raise ValueError('Review the backup and explicitly confirm restore first')
 meta=verify(path);before=backup(root,root/'local/recovery/pre-restore');rollback=root/'local/recovery'/('rollback-'+str(time.time_ns()));rollback.mkdir(parents=True,mode=0o700);written=[]
 try:
  with tarfile.open(path) as archive:
   for r in meta['files']:
    dest=root/r['path'];dest.parent.mkdir(parents=True,exist_ok=True)
    if not dest.resolve().is_relative_to(root.resolve()):raise ValueError('Restore target escapes the data root')
    previous=rollback/r['path'];previous.parent.mkdir(parents=True,exist_ok=True)
    existed=dest.exists()
    if existed:shutil.copy2(dest,previous)
    data=archive.extractfile(r['path']).read()
    if r['path'].endswith('.json') and not r['path'].startswith('local/private/'):
     try:
      value=migrate(json.loads(data),meta['sourceRoot'],str(root))
      if r['path']=='local/app/workflow.json' and value.get('state') in ['running','paused','pausing','cancelling']:
       value.pop('pid',None);value['state']='interrupted';value['active']=False
      data=json.dumps(value,indent=2).encode()
     except (ValueError,UnicodeDecodeError):pass
    temp=dest.with_name(dest.name+'.restore.tmp');temp.write_bytes(data);os.chmod(temp,0o600);os.replace(temp,dest);written.append((dest,previous,existed))
  return {'restored':len(written),'preRestoreBackup':before['path'],'verified':True}
 except:
  for dest,previous,existed in reversed(written):
   if existed:shutil.copy2(previous,dest)
   else:dest.unlink(missing_ok=True)
  raise
def restore(root,path,confirmed):
 lock=root/'local/recovery.lock'
 lock.mkdir(mode=0o700)
 try:return restore_files(root,path,confirmed)
 finally:lock.rmdir()
if __name__=='__main__':
 request=json.load(sys.stdin);root=Path(request['root']).resolve();action=request['action']
 if action=='backup':result=backup(root,Path(request['folder']))
 elif action=='verify':result=verify(Path(request['path']));result={**result,'fileCount':len(result['files']),'files':[],'verified':True}
 elif action=='restore':result=restore(root,Path(request['path']),request.get('confirmed') is True)
 else:raise ValueError('Unsupported recovery action')
 print(json.dumps(result))
