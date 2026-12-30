# Getting started

You need Dart 3.13 or later. The `pubspec.yaml` of the project you measure does not change.

## 1. Install and measure

```console
$ dart pub global activate dart_ratchet
$ cd <directory containing pubspec.yaml>
$ dart_ratchet check
```

This measures `lib` and `bin` and lists the declarations that are over a threshold. If there is at least one error, the exit code is 1.

## 2. Accept existing violations

```console
$ dart_ratchet baseline
$ git add quality_baseline.json
```

Values up to the recorded ones are accepted. Only new violations, and ones that got worse than recorded, fail. When a fix brings a value down, run the same command again to lower the accepted value too.

You can skip this step if you only use the GitHub Action, which compares with the PR's base commit. Create a baseline when you want the same verdict locally.

## 3. Fail CI on regressions

Save the [workflow in the README](../README.md#github-action) as `.github/workflows/quality.yml`. The PR gets one comment with a table of results, updated on every push.

In a monorepo, run the job once per package with a matrix, and set `working-directory`. Each package gets its own summary comment. Put the package in the concurrency group too; otherwise the jobs cancel each other.

```yaml
jobs:
  quality:
    strategy:
      fail-fast: false
      matrix:
        package: [packages/a, packages/b]
    concurrency:
      group: quality-${{ github.event.pull_request.number }}-${{ matrix.package }}
      cancel-in-progress: true
    defaults:
      run:
        working-directory: ${{ matrix.package }}
    # runs-on and the other steps are the same as in the README
    steps:
      - uses: masa-futa/dart_ratchet@v0.3.0
        with:
          working-directory: ${{ matrix.package }}
          analyze: analyze.json
          tests: tests.json
```

Outside GitHub Actions, use the exit code of `dart_ratchet check`.

| Exit code | Meaning |
| --- | --- |
| 0 | Passed |
| 1 | Failed because of violations |
| 2 | No verdict, because of a configuration mistake, a syntax error or similar |

## 4. Change the configuration

Put only what you want to change in `quality.yaml`.

```yaml
paths: [lib] # every path listed here must exist
exclude:
  - "lib/l10n/**"
metrics:
  cyclomatic-complexity:
    threshold: 12
  parameter-count: false
  lcom4: true
```

Three metrics are disabled by default ([measurements](calibration.md)). Turn on the ones that matter to your project.

- `circular-dependency` warns when a change makes files depend on each other in a circle. It skips cases that are usually fine: a new file that joins a circle, and a new circle of two files if one of them is new
- `ignore-comment` warns when more diagnostics are silenced with `// ignore:`. Many of these are justified, so it suits teams that review every one
- `lcom4` warns about classes that could be split. Most of its warnings miss the mark

`circular-dependency` compares with the base commit, not with a baseline file. The GitHub Action does this for you. Locally, measure the commit where your branch started first:

```console
$ git worktree add --detach /tmp/base $(git merge-base HEAD main)
$ dart_ratchet check --root /tmp/base --config quality.yaml --no-baseline --allow-empty --format json --output /tmp/base.json
$ git worktree remove /tmp/base
$ dart_ratchet check --base-report /tmp/base.json
```

In a monorepo, add the path of the package to the root, as in `--root /tmp/base/packages/a`.

If generated libraries such as the output of `flutter gen-l10n` are not committed, add them to `exclude` (for example `lib/l10n/**`). The base commit does not have them, so their cycles would be reported in every pull request.

`ignore-comment` compares with the baseline file, or with the base commit if there is no such file. With neither, it reports nothing. If you have a baseline file, it also reports nothing until you run `dart_ratchet baseline` again. That also accepts everything else that got worse, so do it from the main branch, in its own pull request.

The metrics and their defaults are in [section 2 of the specification](specification.md#2-metrics), and the syntax is in [section 3](specification.md#3-configuration-qualityyaml).

To suppress a single violation, write a comment in the code with a reason. The number of suppressions is always shown.

```dart
// quality:ignore cyclomatic-complexity -- mirrors the state transition table as is
State next(State state, Event event) {
```

## 5. Decide what to fix first

```console
$ dart_ratchet hotspots --since 2026-01-01
```

This lists files that are complex and change often, highest score first. Starting here makes it more likely that reducing existing violations pays off. Git 2.37 or later is required.

```console
$ dart_ratchet modules
```

This lists directories that many files use and that depend on many files themselves, with their instability, abstractness and distance from the main sequence. Look at the top entries for responsibilities to split or dependencies to reverse. The ratios are for reference: a high distance alone is not a problem ([why](calibration.md#evaluating-the-dependency-values)).

```console
$ dart_ratchet cycles
```

This lists files that depend on each other in a circle, with the names that connect them. Look for a constant or helper that would fit better in another file. Not every cycle needs to go: a type and its variants often name each other.

None of these three commands affects the verdict.
