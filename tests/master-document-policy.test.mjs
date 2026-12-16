import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {masterDocumentRefusal as core} from '../lib/master-document-policy.mjs';
import {masterDocumentRefusal as web} from '../web/src/lib/master-document-policy.mjs';
test('master document policy refuses reconstruction and malformed settings, with web/core parity',t=>{
 const root=mkdtempSync(join(tmpdir(),'word-master-policy-'));t.after(()=>rmSync(root,{recursive:true,force:true}));
 const dir=join(root,'local/app');mkdirSync(dir,{recursive:true});
 assert.equal(core(root),null);assert.equal(web(root),null);
 for(const input of ['{}','{"masterDocumentsRequired":true}','{malformed']){
  writeFileSync(join(dir,'preferences.json'),input);assert.equal(web(root),core(root));
  if(input!=='{}')assert.ok(core(root));
 }
 writeFileSync(join(dir,'preferences.json'),'{}');writeFileSync(join(dir,'documents.json'),'{}');assert.match(core(root),/Word master/);assert.equal(web(root),core(root));
});
