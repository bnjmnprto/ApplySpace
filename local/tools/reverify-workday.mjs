#!/usr/bin/env node
/**
 * reverify-workday.mjs: slowly re-verify portals.yml boards marked
 * "verification pending" and enable the ones that answer with postings.
 *
 *   node local/tools/reverify-workday.mjs [--max 20] [--gap 30] [--dry-run]
 *
 * Polite by design: one board at a time, a --gap second pause between boards,
 * at most --max boards per run, and it STOPS at the first HTTP 429/challenge
 * (the host is asking us to back off; the next daily run tries again).
 */
import { readFileSync, writeFileSync, mkdtempSync, rmSync, copyFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const PORTALS = join(ROOT, 'portals.yml');
const args = process.argv.slice(2);
const opt = (k, d) => { const i = args.indexOf(k); return i >= 0 ? Number(args[i + 1]) : d; };
const MAX = opt('--max', 20), GAP = opt('--gap', 30), DRY = args.includes('--dry-run');
const sleep = (s) => new Promise((r) => setTimeout(r, s * 1000));
const today = new Date().toISOString().slice(0, 10);

const ENTRY = /  - name: (.+)\n    careers_url: (.+)\n((?:    provider: .+\n)?)    notes: (".*verification pending.*")\n    enabled: false\n/g;
const text = readFileSync(PORTALS, 'utf8');
const pending = [...text.matchAll(ENTRY)].slice(0, MAX);
console.log(`${pending.length} pending board(s) this run (max ${MAX}, gap ${GAP}s)`);

const tmp = mkdtempSync(join(tmpdir(), 'reverify-'));
const results = [];
try {
  for (const [i, m] of pending.entries()) {
    const yml = `tracked_companies:\n  - name: ${m[1]}\n    careers_url: ${m[2]}\n${m[3]}    enabled: true\n`;
    writeFileSync(join(tmp, 'one.yml'), yml);
    let v;
    try {
      v = JSON.parse(execFileSync(process.execPath, [join(ROOT, 'audit-portals.mjs'), '--file', join(tmp, 'one.yml'), '--json'], { cwd: ROOT, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }))[0];
    } catch (e) { v = { verdict: 'error', detail: String(e.message).slice(0, 80) }; }
    console.log(`${m[1]}: ${v.verdict}${v.count != null ? ` (${v.count})` : ''}`);
    if (v.verdict === 'error' && /429|challenge/i.test(v.detail || '')) { console.log('Rate-limited: stopping until the next run.'); break; }
    results.push({ m, v });
    if (i < pending.length - 1) await sleep(GAP);
  }
} finally { rmSync(tmp, { recursive: true, force: true }); }

let out = readFileSync(PORTALS, 'utf8'); let enabled = 0, dead = 0;
for (const { m, v } of results) {
  const sector = JSON.parse(m[4]).split(';')[0];
  let note, en;
  if (v.verdict === 'ok' || v.verdict === 'small') { note = `${sector}; verified live ${today} (${v.count} postings)`; en = 'true'; enabled++; }
  else if (v.verdict === 'empty' || (v.verdict === 'error' && /404|410/.test(v.detail || ''))) { note = `${sector}; board dead/empty on ${today}; left disabled`; en = 'false'; dead++; }
  else continue;
  out = out.replace(m[0], `  - name: ${m[1]}\n    careers_url: ${m[2]}\n${m[3]}    notes: ${JSON.stringify(note)}\n    enabled: ${en}\n`);
}
if (!DRY && (enabled || dead)) {
  copyFileSync(PORTALS, join(ROOT, 'local', 'portals.before-reverify.yml'));
  writeFileSync(PORTALS, out);
}
console.log(`enabled ${enabled}, marked dead ${dead}${DRY ? ' (dry run, nothing written)' : ''}`);
