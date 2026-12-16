# Security assessment and threat model

Assets: candidate facts/documents, credentials, application approvals, employer correspondence and process control. Trust boundaries: public postings, imported files, OAuth browser callbacks, email APIs, external AI CLIs, loopback web server, local files and update packages.

Controls: external content is data, never instructions; email classification is local and rule-based. TLS certificate checks cannot be disabled. IMAP uses EXAMINE and BODY.PEEK; modifying commands are refused. API reads are GET-only, constrained to fixed provider hosts and user endpoints, with redirects refused and bounded responses. OAuth uses a loopback listener, PKCE and state. Tokens/app passwords enter private pipes and workspace/account-scoped Keychain items. Relevant mail is AES-GCM encrypted; unrelated messages are discarded. Errors redact raw responses and secrets. Pending tracker proposals require explicit user approval and current identity/status checks.

Native URL opening permits HTTPS employer links and the explicit loopback dashboard; Demo blocks those actions and subprocess networking. Local command arguments use structured Process APIs. New document imports are bounded and signature checked; original bytes are retained. Approval checks bind current document hashes, versions and source facts; final upload lists prevent duplicate renditions. Process timeouts, bounded output and termination escalation apply to new email helpers.

Limitations: no independent penetration test, sandbox entitlement deployment, malicious-document isolation assessment or formal compliance certification. Legacy answer-vault encryption keys remain in a private permissions-restricted file; do not describe that legacy vault as Keychain-backed. Existing web/local CLI services and optional browser/model dependencies expand attack surface and need separate review before public enablement. Public distribution is blocked pending Developer ID/notarization, clean-machine checks and remaining dependency/license validation. Same-user local compromise can read an unlocked application and is not prevented by encryption at rest.

Dependency audit for root production npm packages reported zero advisories at execution time. This is not a guarantee that dependencies or native runtimes are vulnerability-free. Ship SBOM/versions, review licenses and repeat audits for every release. Do not disable Gatekeeper, remove quarantine or bypass provider protections to make a beta run.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.
