# Installation, updates and recovery

Engineering preview for Apple silicon, macOS 14.4 build target. Tested on macOS 26.6.2 arm64. The local DMG contains app bundles and an Applications shortcut; ordinary installation is drag-and-drop. This preview is ad-hoc signed and not notarized: public Gatekeeper acceptance is a release blocker. No bypass commands are provided. Obtain Developer ID signing/notarization before distributing it to ordinary users.

The packaged build includes Node and a minimal Python runtime. Optional faithful Word-to-PDF rendering requires separately installed LibreOffice and matching fonts. Optional AI requires a supported installed subscription CLI or local Ollama. Assisted web/browser workflows require their local web/runtime dependencies and are not asserted portable on a clean Mac. Missing prerequisites must be reported; no silent substitutes or paid fallback are allowed.

The personal app uses the preserved existing checkout. A public preview creates `~/Library/Application Support/ApplySpace/Workspaces/Default`; Demo uses `.../Demo` and distinct preferences. A first-launch profile wizard imports original documents and reviews facts. Email and AI may be skipped. No private candidate defaults are bundled.

Manual update: stop search/email, create and verify a data backup, quit main and Monitor, replace only application bundles from a reviewed signed release, then reopen and verify counts/documents. Never replace the workspace with the release source directory. Existing Engine workspaces require a separate explicit Settings update, which validates the bundled manifest, backs up user data and journals changed code for crash recovery. See MANUAL_UPDATES.md. No automatic download or execution is enabled.

Recovery: use Intelligence → Reliability & Recovery to create/verify backups, export history and restore only after explicit confirmation. Keep the private pre-restore checkpoint. Email decryption depends on the original Keychain workspace key. Uninstall: quit both apps and remove binaries; preserve Application Support until you intentionally export/back up and remove the appropriate workspace. Do not delete the personal checkout or global credentials as part of a routine app update.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.
