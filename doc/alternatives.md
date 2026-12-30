# Comparison with existing tools

This compares the versions published on pub.dev as of 2026-12-30, based on reading their READMEs, documentation and source. We did not run them to compare accuracy. "Not found" means we did not find it in what we read.

| | [dartrics](https://pub.dev/packages/dartrics) 1.6.1 | [loam](https://pub.dev/packages/loam) 0.1.18 | [crap4dart](https://pub.dev/packages/crap4dart) 0.33.1 | [assay_cli](https://pub.dev/packages/assay_cli) 0.2.0 | [flutter_quality_ratchet](https://pub.dev/packages/flutter_quality_ratchet) 0.1.1 | dart_ratchet |
| --- | --- | --- | --- | --- | --- | --- |
| Main purpose | Measuring metrics and improving them with AI | Unused code, duplication, sloppiness typical of AI | Risk from complexity and test coverage | Checking rules | Line counts and counts of banned patterns | Stopping metrics from getting worse |
| Cyclomatic complexity | Yes | Yes | Yes | Yes | Not found | Yes |
| LCOM4 | Yes (no default threshold) | Not found | Not found | Not found | Not found | Yes |
| Detects `!` | Not found | Not found | Yes | Yes | Can be written as a regular expression | Yes (increases only) |
| File that records existing violations | Partly (exclusions with reasons; no values) | Yes (no values; a recorded declaration passes even if it gets worse) | Yes (the key includes the line number and a message containing the value) | Yes | Yes (violation or line count per file) | Yes (value per declaration) |
| Compares values before and after | Yes (per declaration; exit code 0 even if they get worse) | Not found | Not found | Overall totals only (does not affect the verdict) | Per file | Yes (fails on regressions) |
| GitHub Action | Not found | Not found | Workflow template | Workflow example | Yes | Yes |
| PR summary comment | Markdown output only | Not found | Not found | Markdown output only | Table on the run's summary page only | Yes |

## When an existing tool is the better choice

- **You want a broad set of metrics, or want AI to fix the code**: dartrics. It goes as far as coupling and cognitive complexity, and cites its sources
- **You want to find unused or duplicate code**: loam
- **You want to look at test coverage as well**: crap4dart
- **You want fewer uses of specific patterns, such as `print` or hard-coded colors**: flutter_quality_ratchet

## Why build this anyway

Among the tools we looked at, none does all three of these.

1. Records the metric values of each declaration and **fails only when a value gets worse**
2. Matches the same declaration even when lines move
3. Shows what to fix as "Before → After" in a single PR comment

dartrics comes closest. Its metrics overlap heavily with ours, it does 2, and it can produce the text for 3 as Markdown. What it lacks is failing on regressions and posting to the PR. So we will not add more metrics to the default verdict ([when a metric is offered](specification.md#2-metrics)), and will focus on it and on how it is communicated. `hotspots`, `modules` and `cycles` only show where to look. If dartrics becomes able to fail on regressions and its JSON is stable, we will consider leaving measurement to it and keeping only the verdict and the comment.
