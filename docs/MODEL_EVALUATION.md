# Evaluation design

The supplied reference corpus contains 60 predeclared synthetic cases labeled during AI-assisted development: 20 employment types, 16 remote-state cases, 10 salary-period cases, 4 duplicate pairs and 10 email categories. It is available as `local/tools/reference-fixtures.json` in the sanitized source.

These are conformance examples and regression cases. They are not independently human-adjudicated, held-out real employer data or a statistically representative sample. No model was trained; a training/development/test split would falsely imply a learned model experiment. Reported metrics describe only these cases. No generalization confidence intervals are claimed.

The reproducible runner emits per-class support, precision, recall, F1, macro-F1, accuracy, confusion matrices and each failure. For real validation, freeze a separately sampled corpus across employers, ATSes, states, languages and difficult negations; have two people label evidence, adjudicate disagreement, publish de-identified labels with permission, and evaluate untouched cases. Track class imbalance, source leakage and prevalence. Evaluate relevance ranking separately from mandatory eligibility and approval.

Known failure risks: mixed-role postings, contradictory remote policy, imprecise state lists, degree alternatives/negation, currency abbreviations, forwarded or templated correspondence, employer aliases and short skill names. Ambiguous email identities are discarded rather than silently assigned. LLM recommendation consistency, live email accuracy, form detection recall and discovery recall remain unmeasured.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.
