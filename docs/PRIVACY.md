# Privacy and data governance

Local-first operation; no telemetry is enabled. Opening the app or refreshing saved records starts no discovery, email or AI work in On Demand mode. Optional searches contact employer sources. Optional AI evaluation can transmit candidate/profile and posting content only through the explicitly selected, guarded provider. Email body content is never sent to external AI by the new email path.

Account connection is explicit and tests read-only access. Sync All or per-account Sync retrieves a bounded lookback; unrelated personal mail is discarded before persistence. Account UUIDs isolate Keychain credentials. Remove Account removes local references/messages belonging only to that account; cross-account duplicates retain their other provenance. Provider consent/app passwords may need revocation in provider settings. Disconnect removes local credentials without deleting tracker history. Remote messages are never sent, moved, deleted or marked read.

Backups are private, hash-verified archives. Email archives are encrypted and require the original workspace's Keychain key; a copied backup alone cannot unlock them on another Mac. The legacy answer vault has a local private key file and is not claimed to provide protection from an account-level compromise. Exports contain personal information unless explicitly redacted; review before sharing. Demo exports contain synthetic information only.

Default retention preserves saved records and documents until the user chooses removal. Historical source documents and approvals remain private; they are not public release assets. Retention automation for all legacy data types is not complete. Use account removal, app backup/export controls and the documented manual workspace deletion procedure. Uninstalling the binary does not erase user data. Never delete a workspace without verifying a backup and stopping all work.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.
