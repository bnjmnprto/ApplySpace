#!/bin/bash
# test-local.sh: tests for the personal tooling in local/ (run after every change and after updates).
cd "$(dirname "$0")/../.." || exit 1
fail=0
run() { echo "== $1"; shift; "$@" || { echo "FAILED"; fail=$((fail+1)); }; }
run premium-workflows node --test local/tools/premium-features-check.mjs
run workflow-refinement node --test local/tools/workflow-refinement-check.mjs
run search-controls node --test local/tools/search-controls-check.mjs
run local-refresh node local/tools/search-refresh-check.mjs
run applyspace-priority node --test local/tools/applyspace-check.mjs
run phase3 node --test local/tools/phase3-check.mjs
run phase2 node --test local/tools/phase2-check.mjs
run upload-selection node --test tests/approved-materials.test.mjs
run document-fidelity node local/tools/document-correction-check.mjs
run lifecycle node local/tools/lifecycle-integration-check.mjs
run intelligence-upgrade node local/tools/intelligence-upgrade-check.mjs
run intelligence node local/tools/intelligence-check.mjs
run md-eligibility node local/tools/md-eligibility.mjs --self-test
run location-filter node local/tools/location-filter-check.mjs
run monitor-snapshot node local/tools/monitor-snapshot-check.mjs
run mail-guard /usr/bin/python3 -I local/tools/mail-watch/imap_fetch.py --self-test
run mail-watch node local/tools/mail-watch/mail-watch-check.mjs
run authorize-script bash -n local/tools/mail-watch/authorize.sh
run location-eligibility node local/tools/location-eligibility.mjs --self-test
run app-data node local/tools/app-data-check.mjs
run eval-queue node local/tools/eval-queue-check.mjs
run app-action bash -c "node local/tools/app-action.mjs refresh >/dev/null"
run portals-valid node validate-portals.mjs
run profile-valid node validate-profile.mjs
run reverify-parse node local/tools/reverify-workday.mjs --max 0 --dry-run
run docx-script bash -n local/tools/make-docx.sh
run daily-script bash -n local/tools/daily-run.sh
run masters-unchanged shasum -a 256 -c local/masters.sha256
run no-personal-files-staged bash -c '[ -z "$(git diff --cached --name-only)" ]'
echo; [ $fail -eq 0 ] && echo "local tests: all passed" || echo "local tests: $fail failed"
exit $fail
