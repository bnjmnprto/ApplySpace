#!/usr/bin/env node
/**
 * usage-guard.mjs: check Claude plan usage before an expensive AI step.
 * Reuses web/src/lib/claude-plan-usage.mjs (the dashboard's meter), which asks
 * the local `claude` binary for `/usage`. No API calls, no cost.
 *
 *   node local/tools/usage-guard.mjs [--max 80] [--json]
 * Exit 0 = verified below the limit; unknown usage pauses with exit 3.
 * exit 3 = at/over the limit: pause full evaluations until the reset time shown.
 */
import { writeJSON } from './operation.mjs';
import { execFileSync } from 'node:child_process';
import { readPlanUsage, desktopBinaries } from '../../web/src/lib/claude-plan-usage.mjs';

const args = process.argv.slice(2);
const mi = args.indexOf('--max');
const max = mi >= 0 ? Number(args[mi + 1]) : 80;
let claude = null;
try { claude = execFileSync('/bin/bash', ['-lc', 'command -v claude'], { encoding: 'utf8' }).trim() || null; } catch {}
const plan = await readPlanUsage({ candidates: [claude, ...(await desktopBinaries())].filter(Boolean) });
if (!plan) {
  const r = { status: 'unknown', max, rows: [] };
  writeJSON('local/app/usage.json', { ...r, checkedAt: new Date().toISOString() });
  console.log(args.includes('--json') ? JSON.stringify(r) : 'PAUSE: usage unknown (could not read /usage); retry when available');
  process.exit(3);
}
const over = plan.rows.filter((r) => r.percent >= max);
const r = { status: over.length ? 'pause' : 'ok', max, rows: plan.rows };
writeJSON('local/app/usage.json', { ...r, checkedAt: new Date().toISOString() });
if (args.includes('--json')) console.log(JSON.stringify(r));
else {
  for (const row of plan.rows) console.log(`${row.percent >= max ? '!!' : 'ok'} ${row.label}: ${row.percent}%${row.resets ? ` (resets ${row.resets})` : ''}`);
  console.log(over.length ? `PAUSE: at or above ${max}%; hold full evaluations until reset.` : `OK: below ${max}%.`);
}
process.exit(over.length ? 3 : 0);
