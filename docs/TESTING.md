# Testing and verification boundaries

Run the inherited core suite with `node test-all.mjs --jobs 2`. The private personal extension suite is `bash local/tools/test-local.sh`; it intentionally checks local masters and is not portable to a sanitized repository. Public reproducible checks: `node --test local/tools/release-check.mjs local/tools/email/email-check.mjs`, `python3 -I local/tools/email/transport_check.py`, and `node local/tools/release-benchmarks.mjs <output>`.

Native credential tests create temporary synthetic Keychain entries, verify account/workspace isolation, remove them and exercise actual subprocess cancellation and stderr-drain recovery. They never use real account credentials. Email protocol tests inject controlled IMAP/API transports and verify read-only commands, UID validity reset, bounded pagination and endpoint rejection. OAuth tests use a real loopback callback and wrong-state/cancellation; they never exchange a real authorization code.

Keep failures and reruns. The baseline core run had one subprocess ETIMEDOUT; its isolated rerun passed. Final logs record whether the full suite passes, warnings and skips. Test counts are not product accuracy. Native screenshots inspect actual normal/reduced views, but do not establish VoiceOver usability, keyboard completeness or independent accessibility acceptance. No live employer submission, mailbox authentication, paid inference, Intel support or Gatekeeper distribution is claimed.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.

## Recorded candidate results

The complete inherited harness passed **28,318 checks, zero failures, 18 warnings** across 1,566 suites. The local extension suite passed. The new Node checks passed 19 cases; native Keychain/process and settings checks, seven Python mail transport checks, five Engine update scenarios, portable document preservation tests and an actual synthetic LibreOffice rendering/approval/upload workflow also passed. These groups overlap regression scenarios: do not add them into a fabricated unique-test total.

The earlier direct `node --test tests/*.test.mjs` invocation was not the supported harness and reported five failures because it lacked fixture initialization and included a duplicate staging tree. Staging was moved outside the repository. The baseline harness timeout passed an isolated rerun and both later full runs. Original logs are retained privately.

The 18 warnings comprise: one allowFail CV synchronization outcome dependent on profile contents; seven inherited author-name heuristic matches; two missing Poppler checks; missing PowerShell and CJK font checks; two opt-in live H1B/key-mint tests intentionally skipped; 19 intentionally unsupported agent/scan_method sources; protection of a user-owned follow-up file; an absent fetched release tag in simulation; and an unreachable no-Git-identity fixture. No paid or live-provider test was enabled to quiet warnings.

Coverage percentages, independent accessibility acceptance and real-world model accuracy are not established by these counts. See raw sanitized logs in the delivery Reports directory.

Workplace/match acceptance: 21 new unit cases and isolated multi-location/profile/history/concurrency integration scenarios pass. The complete inherited harness reports 28,318 passes, zero failures and 18 documented warnings; these counts are not real-world model accuracy. Native normal/reduced, light/dark and three density captures accompany the upgrade. Independent VoiceOver and live-source/geocoder validation remain unclaimed.

## Beta 3 publication snapshot

The Beta 3 development checkout recorded 28,326 core passes, zero failures and 18 warnings. The local workflow suite passed, including a LibreOffice render of a synthetic alternate-master revision. The development checkout's complete local suite includes private-workspace checks.

Run the public unit and benchmark commands in the root README. For the premium integration check, mount the Beta 3 disk image and pass the Demo bundle's `Contents/Resources/Engine` directory to `node local/tools/premium-integration-check.mjs`. The check creates its own temporary copy of that synthetic engine and cleans up the fixture on exit.

The publication checkout passed 53 portable Node checks, seven Python mail-transport checks, all 60 labeled synthetic benchmark cases, and both native builds. The isolated premium check passed against the packaged Demo engine, covering shared counts, reviewed CSV import, duplicate detection, application board transitions, calendar generation, and Demo network blocking.
