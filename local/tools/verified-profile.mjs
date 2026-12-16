import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import * as yaml from 'js-yaml';
import { getCareerOpsRoot } from '../../path-resolver.mjs';
export function verifiedProfile(root=getCareerOpsRoot()) { return yaml.load(readFileSync(join(root,'config/profile.yml'),'utf8')); }
export function graduationLabel(root=getCareerOpsRoot()) {
 const month=verifiedProfile(root).internship_eligibility?.graduation_month;
 if(!/^\d{4}-(0[1-9]|1[0-2])$/.test(month||''))return 'unverified';
 return new Date(month+'-15T12:00:00Z').toLocaleDateString('en-US',{month:'long',year:'numeric',timeZone:'UTC'});
}
