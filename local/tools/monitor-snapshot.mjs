#!/usr/bin/env node
/**
 * monitor-snapshot.mjs: one JSON snapshot for the floating Career-Ops Monitor
 * (local/monitor/) and the daily summary. Read-only, zero-token.
 *
 *   node local/tools/monitor-snapshot.mjs            # print JSON
 *   node local/tools/monitor-snapshot.mjs --write    # also write local/monitor/snapshot.json
 *
 * Counts come from the canonical files: data/applications.md via stats.mjs,
 * data/pipeline.md (Pending = discovered, not yet evaluated), the status ledger
 * data/status-log.tsv, and data/scan-runs.tsv.
 */
import { readFileSync, writeFileSync, existsSync, mkdirSync, renameSync, readdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const parse = (t, d) => { try { return t ? JSON.parse(t) : d; } catch { return d; } };
const latestDaily = () => { try { const f = readdirSync(join(ROOT, 'local', 'daily')).filter((x) => /^\d{4}-\d{2}-\d{2}\.md$/.test(x)).sort().pop(); return f ? f.slice(0, 10) : null; } catch { return null; } };
const read = (p) => (existsSync(join(ROOT, p)) ? readFileSync(join(ROOT, p), 'utf8') : '');

export function parseTracker(md) {
  const rows = [];
  for (const line of md.split('\n')) {
    if (!/^\|\s*\d+\s*\|/.test(line)) continue;
    const c = line.split('|').slice(1, -1).map((s) => s.trim());
    const score = parseFloat((c[4] || '').replace(/\*/g, ''));
    rows.push({ num: c[0], date: c[1], company: c[2], role: c[3], score: Number.isFinite(score) ? score : null, status: c[5], pdf: c[6] });
  }
  return rows;
}

export function pendingCount(md) {
  const i = md.indexOf('## Pending');
  if (i < 0) return 0;
  const rest = md.slice(i + 10);
  const end = rest.search(/\n## /);
  const block = end < 0 ? rest : rest.slice(0, end);
  return (block.match(/^- \[ \]/gm) || []).length;
}

export function recentActivity(statusLog, scanRuns, trackerRows = [], limit = 8) {
  const items = [];
  const sl = statusLog.split('\n');
  const sh = (sl[0] || '').split('\t');
  const col = (name) => sh.indexOf(name);
  for (const line of sl.slice(1)) {
    const c = line.split('\t');
    if (c.length < 3 || !c[0]) continue;
    const pick = (n, i) => (col(n) >= 0 ? c[col(n)] : c[i]) || '';
    items.push({ at: c[0], text: `${pick('company', 2)}: ${pick('from', 4)} → ${pick('to', 5)}`.trim() });
  }
  const rl = scanRuns.split('\n');
  const rh = (rl[0] || '').split('\t');
  const ri = (n) => rh.indexOf(n);
  for (const line of rl.slice(1)) {
    const c = line.split('\t');
    if (!c[0]) continue;
    const found = Number(c[ri('found')] || 0).toLocaleString('en-US');
    items.push({ at: c[0], text: `Search: ${found} postings read, ${c[ri('new_added')] || 0} new` });
  }
  for (const r of trackerRows) {
    if (r.date) items.push({ at: `${r.date}T12:00:00`, text: `${r.status}: ${r.company} (${r.role})${r.score != null ? ` ${r.score}/5` : ''}` });
  }
  return items.sort((a, b) => (a.at < b.at ? 1 : -1)).slice(0, limit);
}

export function buildSnapshot({ tracker, pipeline, statusLog = '', scanRuns = '', mailPending = [], mailEvents = [], mailEnabled = false, lastDaily = null, now = new Date() }) {
  const rows = parseTracker(tracker);
  const by = (s) => rows.filter((r) => r.status === s).length;
  const qualified = rows.filter((r) => r.status === 'Evaluated' && r.score !== null && r.score >= 4.0);
  return {
    generatedAt: now.toISOString(),
    discoveredPending: pendingCount(pipeline),
    tracked: rows.length,
    qualified: qualified.length,
    awaitingReview: qualified.filter((r) => r.pdf && /✅|yes|\.pdf/i.test(r.pdf)).length,
    applied: by('Applied') + by('Responded') + by('Assessment'),
    interviews: by('Interview'),
    offers: by('Offer') + by('Hired'),
    rejections: by('Rejected'),
    topRecommendations: qualified.sort((a, b) => b.score - a.score).slice(0, 5).map((r) => ({ company: r.company, role: r.role, score: r.score })),
    recent: recentActivity(statusLog, scanRuns, rows),
    mail: {
      enabled: mailEnabled,
      pending: mailPending.map((p) => ({ id: p.id, company: p.company, role: p.role, from: p.from_status, to: p.to_status, subject: p.subject })),
      recent: mailEvents.slice(0, 6).map((e) => ({ type: e.type, company: e.company ?? '', subject: e.subject ?? '' })),
    },
    lastDailySearch: lastDaily,
  };
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const snap = buildSnapshot({
    tracker: read('data/applications.md'),
    pipeline: read('data/pipeline.md'),
    statusLog: read('data/status-log.tsv'),
    scanRuns: read('data/scan-runs.tsv'),
    mailPending: parse(read('local/mail-watch/pending.json'), []),
    mailEvents: parse(read('local/mail-watch/events.json'), []),
    mailEnabled: Boolean(parse(read('local/mail-watch/config.json'), {}).enabled),
    lastDaily: latestDaily(),
  });
  const json = JSON.stringify(snap, null, 2);
  if (process.argv.includes('--write')) {
    const out = join(ROOT, 'local', 'monitor', 'snapshot.json');
    mkdirSync(dirname(out), { recursive: true });
    writeFileSync(out + '.tmp', json);
    renameSync(out + '.tmp', out);
  }
  console.log(json);
}
