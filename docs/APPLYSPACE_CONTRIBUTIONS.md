# ApplySpace contributions and source provenance

ApplySpace Beta 3 extends the MIT-licensed Career-Ops 1.41.0 foundation. The inherited code includes job-source adapters, the CLI, the Markdown tracker, canonical status writers, application preparation workflows, templates and the core regression harness. Original copyright and attribution are retained in [LICENSE](../LICENSE) and [third-party notices](THIRD_PARTY_NOTICES.md).

Benjamin Prieto directed and reviewed ApplySpace's product and implementation work. ApplySpace additions include:

- The SwiftUI macOS dashboard, floating Monitor, geometric app icon, configurable dashboard and Monitor metrics, Command-K navigation and application board.
- Explicit search lifecycle controls, a shared dashboard snapshot, and local application state transitions.
- Workplace preferences, geographic eligibility review, explainable candidate matching and market, skills and employer intelligence.
- Versioned document masters and review, approval of exact upload files, and private document history.
- Reviewed opportunity imports, interview preparation, calendar workflows, and local correspondence review with Keychain-backed email credentials.
- An isolated synthetic Demo, portable evaluation fixtures, native acceptance checks and the macOS engineering preview.

The publication snapshot is based on the verified Beta 3 source export and starts a new Git history. Its upstream baseline is [Career-Ops commit `22a615d`](https://github.com/career-ops-hq/career-ops/commit/22a615dd3907d924bbb2995dbe76f64056a73f2e). Publication-specific changes cover documentation, build-only switches and temporary isolation for the premium integration check. The prerelease disk image is the verified Beta 3 engineering preview.
