// Mirror of lib/master-document-policy.mjs because Turbopack is scoped to web/.
// tests/master-document-policy.test.mjs verifies parity.
/** A configured Word-master workflow must not fall back to generic reconstruction. */
import { readFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';
export function masterDocumentRefusal(root) {
  const path=join(root,'local/app/preferences.json');
  let preferences={};
  try { preferences=JSON.parse(readFileSync(path,'utf8')); }
  catch(error) { if(error.code!=='ENOENT')return 'Document preferences could not be read. Repair them before generating application documents.'; }
  if(preferences.masterDocumentsRequired===true || existsSync(join(root,'local/app/documents.json')))return 'This workspace requires original Word master templates. Prepare, edit and compare documents in ApplySpace → Documents; generic HTML regeneration is disabled.';
  return null;
}
