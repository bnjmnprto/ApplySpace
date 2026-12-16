# Candidate Match Analysis methodology 2.0

The native component uses one shared deterministic analysis in cards, tables, detail panels, Skills Intelligence and Market Intelligence. Defaults: technical skills .35, education .20, professional experience .20, industry .15, career objectives .10. Explicit legacy weights map role to objectives and retain their proportions; user edits to the five-part model must total 100%.

- **Skills:** named employer skills documented in reviewed matching fields or positive authoritative CV lines. Verified matches earn 1, explicitly partial qualifications .5, confirmed missing or unverified skills 0 in this documented-overlap measure. Every gap shows its evidence status and mandatory/preferred/unspecified importance. A completely missing skill inventory remains unscored. Lexical evidence is not a proficiency test, and undocumented does not mean absent.
- **Education:** compare an explicit required degree alternative with an explicitly reviewed completed degree. Current enrollment or a professional doctorate is not inferred to be a completed research PhD. Complex alternatives/negation require review.
- **Experience:** reviewed professional years divided by an explicit required minimum, capped at 1. Independent projects never become employment tenure. If either side is missing, the dimension is unknown. This scalar is not a semantic measure of relevance.
- **Industry:** exact agreement between a reviewed target industry and the captured industry label. Missing candidate targets or employer industry remain unknown; taxonomy mismatches require review.
- **Career objectives:** cosine similarity of binary target-title tokens. It is lexical overlap, not an embedding or trained recommendation model.

Overall = round(100 × sum(known dimension value × weight) / sum(known weights)). Five-point evidence fit = rounded overall / 20. Evidence completeness = known configured weight / total configured weight; it is not statistical confidence. Unknown dimensions are omitted from the denominator and prominently labeled Preliminary. Scores do not predict interviews, offers or employment. All five dimensions may legitimately be unknown.

Workplace preferences, geographic support, academic/graduation requirements, work authorization and mandatory certifications have independent statuses. An excellent professional score never overrides an excluded arrangement, residency restriction or missing authorization. Historical saved Career-Ops 1–5 evaluations remain unchanged and separate from this versioned evidence-fit scale.

Fingerprints bind candidate source/profile version, relevant employer fields, preferences, weights and method version. Display status, queue position and historical fit do not create duplicate analyses. Re-evaluation stores immutable fingerprint-keyed JSON under private local/match-history; unchanged inputs reuse the same entry. Changed candidate facts, employer requirements or preferences retain prior analyses for comparison. Recovery backups include that history.

Source coverage is limited to captured text and a disclosed skill vocabulary. No learned/semantic model, calibrated confidence, independent real-world accuracy or automatic fact extraction approval is claimed. The legacy supplementary matcher remains available for compatibility tests; the new visible component and market analysis use methodology 2.0.
