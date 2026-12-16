<p align="center">
  <img src="docs/assets/applyspace-icon.png" alt="ApplySpace geometric app icon" width="112">
</p>

# ApplySpace

**ApplySpace 1.0 Beta 3** is a local-first macOS workspace for managing a job search. It brings opportunity discovery, application tracking, evidence review and document preparation into one app, with a floating Monitor for search controls and status at a glance.

## What you can do

- Review the career dashboard, run an on-demand search and track jobs and internships using shared counts across the app and Monitor.
- Move application records through a Kanban board, filter saved opportunities and use Command-K to navigate the workspace. Employer submissions require a separate review.
- Compare requirements against reviewed candidate evidence, with separate workplace and geographic eligibility checks.
- Maintain document masters and prepare versioned résumé and cover-letter drafts. Review the exact files before approving their use.
- Explore market and employer data, prepare for interviews and record follow-ups and calendar events.
- Try these workflows with synthetic Demo data in a separate workspace. Demo generates its own fixtures and disables live provider access and employer actions.

## Beta 3 in Demo Mode

These screenshots show the native Beta 3 interface with synthetic records.

![Career Overview in Demo Mode](Screenshots/premium-overview.png)

| Application board | Compact Monitor |
| --- | --- |
| ![Application board in Demo Mode](Screenshots/premium-application-board.png) | ![Compact Monitor in Demo Mode](Screenshots/premium-monitor-compact.png) |

## Architecture and stack

The desktop app and Monitor use SwiftUI, AppKit and Foundation. Node.js runs search, scoring and application workflows. Python supports document processing and read-only mail transports. The inherited Next.js workspace provides optional browser-assisted workflows. The canonical records use Markdown, TSV and JSON, and macOS Keychain holds credentials.

```mermaid
flowchart LR
    UI["macOS app and Monitor"] --> Actions["Local action handlers"]
    Actions --> Search["On-demand search controller"]
    Search --> ATS["Public job sources"]
    ATS --> Match["Opportunity and candidate evidence"]
    Actions --> Records["Local application records"]
    Match --> Records
    Records --> Snapshot["Shared dashboard snapshot"]
    Snapshot --> UI
    Actions --> Documents["Versioned documents and approvals"]
    Mail["Optional read-only mail"] --> Review["User review of proposed changes"]
    Review --> Records
    Mail --> Keychain["macOS Keychain"]
```

[Architecture and data flow](docs/ARCHITECTURE.md) · [Data pipeline](docs/DATA_PIPELINE.md)

## Explainable matching

Candidate Match Analysis combines reviewed evidence across five dimensions. Its defaults are skills (35%), education (20%), professional experience (20%), industry (15%) and career objectives (10%). The score uses dimensions with captured evidence and reports evidence completeness separately. Workplace, geographic and other eligibility checks are reported independently. The score expresses documented alignment with a posting. [Matching methodology](docs/MATCHING_METHODOLOGY.md)

## Install or build

The Beta 3 prerelease includes a macOS disk image for **Apple silicon** with a **macOS 14.4** deployment target. Open **ApplySpace Demo.app** to explore the synthetic workspace. The app bundles are **ad-hoc signed and unnotarized**. This preview has been exercised on macOS 26.6.2 arm64. Developer ID signing and public distribution validation are pending. [Beta 3 prerelease](https://github.com/bnjmnprto/ApplySpace/releases/tag/v1.0.0-beta.3) · [Installation and prerequisites](docs/INSTALLATION.md)

On an Apple silicon Mac with Swift and the macOS SDK, these commands compile and locally sign the apps inside the checkout.

```bash
bash local/app/build.sh --build-only
bash local/monitor/build.sh --build-only
```

## Tests and reproducible evaluation

The Beta 3 development checkout recorded **28,326 core checks passed**, **0 failures** and **18 warnings**. The local workflow suite also passed. In the publication checkout, all **53 portable Node checks**, **7 Python mail-transport checks**, and **60 labeled benchmark cases** passed. Both native apps compiled, and the packaged Demo Mode passed the isolated workflow check. The following commands run the portable checks and benchmark from a fresh checkout. Use a Node.js version supported by `package.json`.

```bash
npm ci --ignore-scripts
node --test local/tools/release-check.mjs local/tools/premium-features-check.mjs local/tools/workplace-match-check.mjs local/tools/email/email-check.mjs local/tools/engine-update-check.mjs
python3 -I local/tools/email/transport_check.py
node local/tools/release-benchmarks.mjs /tmp/applyspace-benchmarks
```

The benchmark uses labeled synthetic fixtures to report reproducible conformance and timing results. [Test scope and results](docs/TESTING.md) · [Benchmarks](docs/BENCHMARKS.md) · [Evaluation fixtures](local/tools/reference-fixtures.json)

## Security, privacy and limitations

ApplySpace stores candidate data locally. Optional email access uses read-only transports and credentials stored in Keychain. Users review proposed correspondence changes, document versions and employer-facing actions. [Security](docs/SECURITY.md) · [Privacy](docs/PRIVACY.md)

Matching depends on the source evidence available for each listing. Live mail authorization, supported AI-provider availability, clean-Mac distribution and accessibility acceptance require further validation. Faithful Word-to-PDF rendering requires a compatible LibreOffice installation and source fonts. [Known limitations](docs/KNOWN_LIMITATIONS.md) · [Development roadmap](docs/ROADMAP.md)

## Origin and contributions

ApplySpace builds on [Career-Ops](https://github.com/career-ops-hq/career-ops), copyright © 2026 Santiago Fernández de Valderrama and distributed under the MIT license. Benjamin Prieto directed and reviewed the ApplySpace additions, including the macOS app and Monitor, on-demand workflow controls, candidate intelligence, application board, document review and workspaces, local mail review, and synthetic Demo. [Contribution breakdown](docs/APPLYSPACE_CONTRIBUTIONS.md) · [MIT license](LICENSE) · [Third-party notices](docs/THIRD_PARTY_NOTICES.md)
