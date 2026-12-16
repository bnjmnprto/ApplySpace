# Known limitations and public release blockers

- This is an engineering preview, not a production-ready public release. No artifacts or repository were published.
- Gmail requires an enabled API and registered desktop OAuth client; read-only scope verification may apply. Microsoft requires registered public-client configuration and delegated Mail.Read consent; tenant policy can block it. Yahoo/iCloud require available app passwords. No real account was connected during development.
- Claude/Codex require supported subscription CLI metadata that can prove no paid-credit fallback; ambiguous credit status blocks inference. Ollama requires a local installed model. No usage limits are bypassed.
- Workplace preferences support remote, hybrid and on-site arrangements and configured countries/provinces/cities. US state evidence has the deepest dedicated parser; international wording is conservative. Complex state lists and contradictory prose require review. Generic US remote is not statewide verification.
- The supplementary matcher is a rules/lexical baseline, not a semantic or trained model. All 60 accuracy examples are synthetic and AI-assisted labels. Independent real-world accuracy, retrieval recall and LLM consistency are unmeasured.
- Some saved employer feeds have errors/partial results. Coverage is not comprehensive. Cumulative visits are not unique relevant postings.
- Public document rendering depends on LibreOffice/fonts. A synthetic imported DOCX passed actual rendering, approval and stale-file refusal. Arbitrary complex layouts, headers, multilingual fonts and optional assisted browser workflows still need clean-machine testing. Existing personal approved files remain preserved.
- Legacy answer-vault keys are permissions-protected local files rather than Keychain-backed. Email has configurable local retention, export, disconnect and credential removal; broader workspace deletion remains a documented manual process. Email backups need the original Keychain key/workspace.
- Engine updates are explicit, local, manifest-checked code-only operations with backup and interrupted-update recovery. A real killed-updater recovery fixture passed; power-loss atomicity and downloaded update authenticity are not claimed. No automatic updater is enabled.
- Ad-hoc signatures do not establish trusted public distribution. Developer ID, notarization/stapling and clean-Mac Gatekeeper acceptance remain blocked. Intel is unverified.
- Screenshots and fixture tests do not substitute for independent VoiceOver, accessibility, penetration or usability reviews. No compliance guarantees are claimed.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.

- Source expansion and a held-out employer census remain incomplete. The audit explains saved-count denominators and failed feeds but cannot establish discovery recall. No new live search was run for release acceptance.
- Semantic embeddings, trained recommendation models, an independently human-labeled held-out dataset, comprehensive multilingual geographic interpretation, and a binary code-coverage report are not implemented. Current matching is an explainable lexical/rules supplement to preserved saved evaluations.
- The neutral public document adapter preserves imported DOCX exactly and replaces only explicit employer/role placeholders. It deliberately does not perform unrestricted AI rewriting. Optional fonts and LibreOffice are not bundled. No notarized clean-machine document acceptance is claimed.
- Third-party notices and runtime licenses are bundled, but a legal licensing/trademark clearance and full transitive distribution review remain release gates. The product name is not represented as legally cleared.

Commute calculations require explicit coordinates and use straight-line distance. No automatic postal geocoder, road routes or commute-time service is included. Visual matching is a five-dimension lexical/rules model with explicit unknowns; it is not a trained semantic or calibrated hiring model.
