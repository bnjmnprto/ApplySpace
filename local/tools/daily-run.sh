#!/bin/bash
# daily-run.sh: zero-token job search, every 3 hours 06:00–21:00 (launchd: local.careerops.daily).
# After the search it hands off to the evaluation queue (local.careerops.eval).
# Steps keep going after a failure; each exit code goes into the log and the summary.
# Never evaluates with AI, never applies, never sends anything.
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
# Standalone/launchd entry points enter the same controller; never launch an independent search.
if [ -z "${APPLYSPACE_RUN_ID:-}" ]; then
  if [ "${CAREER_OPS_MANUAL:-0}" = "1" ]; then exec node local/tools/operation.mjs --manual; fi
  exec node local/tools/operation.mjs --scheduled
fi
# On Demand and On Launch never run from a calendar agent.
MODE=$(node -e 'try{console.log(JSON.parse(require("fs").readFileSync("local/app/preferences.json")).mode)}catch{console.log("on-demand")}')
if [ "$MODE" != "scheduled" ] && [ "${CAREER_OPS_MANUAL:-0}" != "1" ]; then exit 0; fi
DAY="$(date +%F)"
LOG="local/logs/daily-$DAY.log"
SUM="local/daily/$DAY.md"
LOCK="local/logs/.daily.lock"
if ! mkdir "$LOCK" 2>/dev/null; then echo "$(date) another run is active" >> "$LOG"; exit 0; fi
trap 'rmdir "$LOCK"' EXIT
step() { local name="$1"; shift; echo "== $(date +%T) $name" >> "$LOG"; "$@" >> "$LOG" 2>&1; local rc=$?; echo "-- $name exit=$rc" >> "$LOG"; STATUS+="$name=$rc "; return 0; }
STATUS=""
before=$(grep -c '^- \[ \]' data/pipeline.md 2>/dev/null); before=${before:-0}
# 1. Scan every enabled employer (dedup against history and tracker is built in).
step scan node local/tools/workplace-discovery.mjs --quiet
# 2. Once a day: slowly re-verify up to 15 Workday boards that were rate-limited before.
if [ ! -f "local/logs/.reverified-$DAY" ]; then
  step reverify node local/tools/reverify-workday.mjs --max 15 --gap 40
  touch "local/logs/.reverified-$DAY"; find local/logs -name '.reverified-*' -mtime +3 -delete 2>/dev/null
fi
# 3. Pipeline health + monitor snapshot.
step verify node verify-pipeline.mjs
step snapshot node local/tools/monitor-snapshot.mjs --write
step appdata node local/tools/app-data.mjs --write
after=$(grep -c '^- \[ \]' data/pipeline.md 2>/dev/null); after=${after:-0}
new=$((after - before)); [ "$new" -lt 0 ] && new=0
today_new=$(awk -F'\t' -v d="$DAY" '$2==d && $6=="added"' data/scan-history.tsv | wc -l | tr -d ' ')
{
  echo "# ApplySpace daily summary: $DAY"
  echo
  echo "- New postings found today: **$today_new** (this run: $new; pending evaluation: $after)"
  echo "- Last search: $(date '+%H:%M')"
  grep -E '^(Filtered by|New offers added|Total jobs)' "$LOG" | sed 's/^/- /'
  echo "- Step results: $STATUS"
  echo
  echo "## New postings"
  awk -F'\t' -v d="$DAY" '$2==d && $6=="added" {print "- " $5 ": " $4 " (" $7 ")"}' data/scan-history.tsv | head -80
  echo
  echo "## Follow-ups due"
  node followup-cadence.mjs --summary --overdue-only 2>/dev/null | head -25
  echo
  echo "## Closing soon"
  node closing-soon.mjs --summary 2>/dev/null | head -15
  echo
  echo "New postings are screened and evaluated automatically by the evaluation queue (ApplySpace app → Automation)."
} > "$SUM"
fails=$(echo "$STATUS" | grep -o '=[1-9][0-9]*' | wc -l | tr -d ' ')
msg="$new new posting(s); $after awaiting evaluation."
[ "$fails" -gt 0 ] && msg="$msg $fails step(s) had errors; see log."
# Notify only when something happened (searches run 6 times a day).
if [ "$new" -gt 0 ] || [ "$fails" -gt 0 ]; then
  /usr/bin/osascript -e "display notification \"$msg\" with title \"ApplySpace search\"" >/dev/null 2>&1 || true
fi
# Hand off to the evaluation queue (it screens first and respects the daily budget and usage guard).
# Evaluation is the next stage of this one owned cycle; never kickstart a second worker.
echo "$(date +%T) done: $msg" >> "$LOG"
# Keep 30 days of logs and summaries.
find local/logs -name 'daily-*.log' -mtime +30 -delete 2>/dev/null
find local/daily -name '*.md' -mtime +60 -delete 2>/dev/null
