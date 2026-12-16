# Architecture

```mermaid
flowchart TD
 Native[SwiftUI main application] --> Actions[Explicit local command boundary]
 Monitor[SwiftUI Monitor] --> Actions
 Native --> Email[Native email coordinator]
 Email --> Keychain[Per-account macOS Keychain]
 Email --> Transport[Read-only IMAP / OAuth helpers]
 Transport --> Match[Local correspondence rules]
 Match --> Approval[Pending proposals; user approval]
 Approval --> Writers[Canonical tracker writers]
 Actions --> Controller[Persistent search controller / owned process groups]
 Controller --> ATS[Public ATS adapters and guarded HTTP]
 ATS --> Posting[Normalized opportunities]
 Posting --> Evidence[Deterministic extraction / optional guarded AI]
 Evidence --> Writers
 Writers --> Files[Private Markdown / TSV / JSON state]
 Files --> Snapshot[Shared local app-data snapshot]
 Snapshot --> Native
 Snapshot --> Monitor
 Files --> Materials[Versioned documents / hashes / approvals]
 Files --> Analytics[Cohort analytics / supplementary matching]
```

The native layer renders a disposable read model; it does not own the canonical tracker. `data/applications.md` stores application rows, `data/status-log.tsv` stores observations, `local/app/opportunities.json` stores normalized postings, and `local/app/documents.json` stores current logical document metadata and private history references. `workflow.json` checkpoints process-owned work. The encrypted email archive contains account metadata, relevant correspondence and proposals; credentials are separate Keychain items keyed by workspace hash and account UUID.

Atomic rename protects snapshot writes; explicit locks protect canonical workflow and document mutations. Process ownership and cancellation barriers prevent stopped cycles from starting more work. This file-based design is inspectable and compatible with the inherited CLI. It is not a transactional multi-user database; cross-file failures need journal/reconciliation and verified backups.

Public Engine files and runtimes live in the application bundle; a separate writable workspace is initialized in Application Support. Personal builds keep the existing checkout. Demo has its own workspace and preferences.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.
