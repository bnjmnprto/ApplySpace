# Reproducible benchmarks

- employment: 20/20 correct; accuracy 1.000; macro-F1 1.000.
- remote: 16/16 correct; accuracy 1.000; macro-F1 1.000.
- salaryPeriod: 10/10 correct; accuracy 1.000; macro-F1 1.000.
- duplicateIdentity: 4/4 correct; accuracy 1.000; macro-F1 1.000.
- emailCategory: 10/10 correct; accuracy 1.000; macro-F1 1.000.

Deterministic matching returned identical outputs in 100 repetitions. A local 1,000-record synthetic market workload had median 12.23 ms and p95 14.49 ms across 20 runs on Apple M5 Pro, v26.13.0, arm64. This excludes network, model inference, native rendering and cold startup. RSS is reported for the benchmark process only in the machine-readable JSON.

Run `node local/tools/release-benchmarks.mjs <output-folder>` from the sanitized source after installing declared dependencies. Reference data, code and raw samples accompany the report. Environment and timestamps are recorded. Do not compare these timings with live end-to-end search latency.

Email cancellation was measured against a real sleeping subprocess, not just a UI flag. Search regression fixtures exercise actual owned workers, subprocess trees, pause/resume checkpoints and no-restart behavior. Final execution logs are separate from this synthetic accuracy benchmark.


Status: local 1.0 engineering preview, not publicly released or certified production-ready. No publishing, paid AI calls, real mailbox access or employer submission was performed for release validation.

## Saved-snapshot optimization

A read-only local benchmark of a 409-record saved workspace measured six separate Node snapshot processes before and after parsing opportunities once and indexing by URL. Before: 2112, 2054, 2178, 2013, 2011, 2154 ms. After: 1290, 1196, 1225, 1215, 1263, 1256 ms. Mean fell from 2087 to 1241 ms (about 41%). This small, uncontrolled, single-machine warm-cache comparison excludes network and model work. It is not an end-to-end search benchmark and does not establish clean-machine startup performance.

With the new five-dimension/workplace read model enabled, three separate warm-host Node snapshot/import/serialization processes for the private 409-record dataset took 1747, 1749 and 1723 ms (9,304,421 serialized bytes). This is a new workload, not directly comparable to the old smaller snapshot. No live search, model or network work is included; no performance gain is claimed for this change.
