## 0.3.0

- `ignore-comment` warns when more diagnostics are silenced with `// ignore:` or `// ignore_for_file:`. It is disabled by default; write `ignore-comment: true` under `metrics` in `quality.yaml` to use it
- `circular-dependency` warns when a change adds a circular dependency or makes one larger, and shows the names that connect the files. It skips cases that are usually fine: a new file that joins a circle, and a new circle of two files if one of them is new. It is disabled by default, and compares with the base commit, which the GitHub Action measures
- `check` lists the two new metrics as disabled unless you turn them on. The verdict does not change

## 0.2.0

- `modules` lists the directories that many files use and that depend on many files, with their instability, abstractness and distance from the main sequence. It does not affect the verdict
- `cycles` lists files that depend on each other in a circle, and the names that connect them. It does not affect the verdict either
- Fixes `check`, `baseline` and `hotspots` stopping with an error when a `pubspec.yaml` is not valid UTF-8. The code is then read with the latest grammar, as with any other broken `pubspec.yaml`

## 0.1.1

- First version on pub.dev. Adds an example and explains the difference from `dart analyze`; the behavior is the same as 0.1.0

## 0.1.0

First release.

- `check` measures complexity, size, cohesion, and type and null safety, and fails on violations with severity `error` (by default, complexity and nesting). The other metrics only warn, and LCOM4 is disabled by default
- `baseline` records existing violations, so that only new ones and regressions fail
- `hotspots` lists complex files that change often
- `report` combines the results of `check`, `dart analyze` and tests into one Markdown summary
- `quality.yaml` changes thresholds, metrics and paths. `// quality:ignore <metric> -- <reason>` suppresses one violation
- The GitHub Action posts one summary comment per pull request, and comments on up to 10 violations that made the check fail
