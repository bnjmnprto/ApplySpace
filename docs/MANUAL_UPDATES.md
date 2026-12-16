# Manual application and Engine updates

User configuration and records live outside the app bundle. First create and verify a backup from Settings. Replace the application using a locally reviewed artifact from a trusted source; do not delete its workspace. On the next launch, the app does not automatically replace existing workspace Engine code.

Open Settings → Runtime/dependencies → Update workspace Engine. Review the local bundled version and confirm. The helper checks the bundle manifest and SHA-256 values, refuses user-layer paths and symlinks, acquires search/update locks and requires a verified data backup. Only changed code files are replaced. Prior code and an append-only recovery journal remain private. A second confirmation recovers an interrupted update before any new update. A still-running updater cannot be recovered concurrently.

Local hashes detect corruption; an attacker who can replace both code and manifest is outside that guarantee. Public releases still need Developer ID signatures, notarization and authenticated delivery. No automatic downloads or paid services are involved. Do not bypass Gatekeeper.
