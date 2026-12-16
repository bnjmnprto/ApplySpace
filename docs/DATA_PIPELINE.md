# Data pipeline and discovery audit

Public employer feeds → robots/rate-limit guards → paginated ATS adapters → normalized posting → canonical identity / repost evidence → deterministic remote and academic screening → saved opportunities → optional included-usage AI evaluation → approved application package → local tracker.

The existing engine includes Greenhouse, Lever, Ashby, Workday, SmartRecruiters and iCIMS adapters. Pagination reports partial boards rather than treating incomplete results as proof of closure. Internship discovery retains source health, backoff, source URL and check timestamps. Failed or challenged feeds are reported, not bypassed.

A read-only local audit observed **447,460 cumulative posting visits**, **409 retained opportunities** and **15 active student opportunities**. These are different populations: visits include repeat scans and irrelevant positions. They cannot establish internship recall. Current disjoint buckets were {'Active student record': 15, 'Other active role': 89, 'Screened': 295, 'Expired': 10}. There were 273 saved descriptions and 14 unknown posting dates. Exact snapshot URL duplicates: 0. Possible repost links: 54.

Source health had 88 observations: 57 success, 2 partial and 29 errors. No new searches were run to make these numbers look better. Remaining work includes adjudicating failed feeds against an independent employer census. The existing source coverage is substantial, but completeness and false-negative rate are unmeasured.

Classification distinguishes internships/student programs/co-ops, graduate programs, contract, part-time, full-time, entry-level, apprenticeship and research opportunities. Missing type remains unspecified. US-remote alone remains unverified; a configured state and employer evidence are required. Other countries need manual review. Salary periods/currencies are never silently combined.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.
