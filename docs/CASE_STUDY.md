# ApplySpace: controlled career intelligence on a local-first desktop

**Problem.** A job-search assistant needs more than plausible recommendations. Users must understand which opportunities are relevant, what remains unverified, which document revision is approved, and whether background work has actually stopped.

**Approach.** Benjamin Prieto defined and reviewed the product direction, data-integrity requirements, remote/internship needs and document approval workflow. Implementation used AI-assisted development with Codex. ApplySpace builds on Career-Ops; it does not claim independent authorship of the inherited engine. Native SwiftUI presentation and Monitor, priority queues, shared population definitions, document guards, explicit process orchestration, career intelligence and the geometric identity are ApplySpace-specific extensions.

**Engineering.** A local read model unifies Markdown/TSV/JSON records without replacing the canonical writers. Process-owned cycles preserve checkpoints and enforce cancellation. Documents bind approval to file hashes/revisions. Email onboarding scopes credentials per account and workspace, uses read-only transports and exposes evidence before approved tracker transitions. Public builds separate application code from candidate workspaces; Demo supplies synthetic data and blocks real integrations.

**Data science.** The supplementary matching baseline exposes component weights and evidence coverage, while market charts disclose observed cohorts and missing data. A reproducible synthetic conformance corpus reports per-class metrics and failure outputs. Its limitations are explicit: fixture accuracy is not real-world accuracy or a claim of representative labor-market coverage.

**Results and next gate.** Actual test logs, benchmark JSON, source-health audit and native screenshots accompany this preview. The private opportunity corpus and approved documents were protected by verified backups and acceptance comparisons. Public release is gated on provider registrations/live consent, notarization, clean-machine portability, independent labels and further accessibility/security work. This candid boundary is part of the engineering outcome, not an omitted release step.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.
