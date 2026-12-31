# dart_ratchet

A CLI and GitHub Action that measures Dart / Flutter code quality and fails CI **only on regressions**.

> Early release: anything may change before 1.0. Tested on Linux and macOS; not yet on Windows.

## How it differs from `dart analyze`

`dart analyze` checks the code against rules. `dart_ratchet` measures the code and compares the numbers with how they were before.

One of those numbers is complexity, which counts the paths through a function. It starts at 1 and goes up by one for each `if`, loop, `case`, `&&` and so on. The default limit is 15.

![The same pull request in both tools. dart analyze looks at the code as it is now and finds no issues. dart_ratchet sees that the complexity went from 12 to 18, over the limit of 15, and fails.](https://raw.githubusercontent.com/masa-futa/dart_ratchet/main/doc/images/difference.png)

| | `dart analyze` | `dart_ratchet` |
| --- | --- | --- |
| Asks | Does the code break a rule? | Did the code get worse? |
| Finds | Type errors, likely bugs, style problems | Functions that grow too complex, deep or long, and more `!`, `as` and `dynamic` |
| Compares with | Nothing; only the current code | The recorded values, or the base of the pull request |
| Code that was already bad | Reported every time, until you fix, ignore or turn it off | Accepted, as long as it does not get worse |

By default, CI fails when complexity or nesting goes over its limit, or gets worse when it is already over. The other metrics only warn. You can change this in `quality.yaml`.

It does not replace `dart analyze`. Run both; the GitHub Action shows the two results in one table.

### Why "ratchet"

A ratchet turns in one direction only. Record today's values, and you can adopt the tool in an old codebase without fixing everything first. When code improves, record it again, and that becomes the new line.

![Complexity of one function over four pull requests. It starts at 24, over the limit of 15, and is accepted. Raising it to 27 fails. Lowering it to 19 passes and is recorded, so 22 then fails.](https://raw.githubusercontent.com/masa-futa/dart_ratchet/main/doc/images/ratchet.png)

## CLI

```console
$ dart pub global activate dart_ratchet
$ dart_ratchet check       # measure and judge
$ dart_ratchet baseline    # accept today's violations
$ dart_ratchet hotspots    # list complex files that change often
$ dart_ratchet modules     # list directories that many files use and that depend on many
$ dart_ratchet cycles      # list files that depend on each other in a circle
```

### Find what to fix first

`hotspots`, `modules` and `cycles` only show information. They never affect the verdict.

| Command | Question it answers |
| --- | --- |
| `hotspots` | Which complex files do we keep changing? |
| `modules` | Which directories do many files use, and also depend on many files? Also shows instability, abstractness and distance from the main sequence |
| `cycles` | Which files depend on each other in a circle, and because of which names? |

`cycles` shows the way around, so you can see what to move. Here `packageName` is in the wrong file:

```console
$ dart_ratchet cycles
1. 2 files, 1 loop
   lib/src/command_runner.dart uses UpdateCommand
   → lib/src/commands/update.dart uses packageName
   → lib/src/command_runner.dart

Measured 2 files (0 excluded) / 1 cycle
```

[Getting started](doc/getting-started.md#5-decide-what-to-fix-first) explains how to read them.

### Checks you can turn on

These are off by default, because how useful they are depends on the project. Turn on the ones you want in `quality.yaml`:

```yaml
metrics:
  circular-dependency: true
  ignore-comment: true
```

| Metric | Warns when | Worth a look in our samples |
| --- | --- | --- |
| `circular-dependency` | A change makes files depend on each other in a circle, or makes such a circle larger | 71% |
| `ignore-comment` | A file silences more diagnostics with `// ignore:` or `// ignore_for_file:` | 40% |

`circular-dependency` [skips cases that are usually fine](doc/specification.md#27-new-circular-dependencies-circular-dependency): a new file that joins a circle, and a new circle of two files if one of them is new. The `cycles` command still lists them.

A third one, `lcom4`, looks for classes that could be split, but most of its warnings miss the mark. [How we measured](doc/calibration.md) explains the numbers, and [Getting started](doc/getting-started.md#4-change-the-configuration) what each check compares with.

## GitHub Action

```yaml
name: Quality check
on: pull_request

permissions:
  contents: read
  pull-requests: write

jobs:
  quality:
    runs-on: ubuntu-latest
    # After several quick pushes, keep an older result from overwriting the comment.
    concurrency:
      group: quality-${{ github.event.pull_request.number }}
      cancel-in-progress: true
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 2 # to compare with the base commit
      - uses: dart-lang/setup-dart@v1
      - run: dart pub get
      - run: dart analyze --format=json > analyze.json || true
      - run: |
          rm -f tests.json
          dart test --file-reporter=json:tests.json || true
      - uses: masa-futa/dart_ratchet@v0.3.0
        with:
          analyze: analyze.json
          tests: tests.json
```

The `|| true` is there because the Action turns analysis and test failures into a single pass or fail. For Flutter, replace `setup-dart` with an action that installs Flutter, and use `flutter` instead of `dart` for `pub get` and `test`.

The supported event is `pull_request`. The Action fails on `pull_request_target`, because the PR's changes cannot be measured there.

| Input | Default | Description |
| --- | --- | --- |
| `working-directory` | `.` | Location of the package to measure |
| `analyze` / `tests` / `arch-tests` | None | Output file of each tool, relative to `working-directory`. If omitted, the check does not appear in the table |
| `comment` | `true` | Whether to post the summary on the PR |
| `line-comments` | `true` | Whether to post up to 10 comments on the quality metric violations that made the check fail |

The outputs are `passed` (`true` if the check passed) and `report` (location of the JSON from `check`). Dart 3.13 or later is required.

PRs from forks get no comments, because GitHub does not grant them write permission. The verdict and the summary on the run's summary page are the same.

## Documentation

- Getting started: [doc/getting-started.md](doc/getting-started.md)
- Guide for AI agents: [doc/ai-guide.md](doc/ai-guide.md)
- JSON format: [doc/json-schema.md](doc/json-schema.md)
- Specification: [doc/specification.md](doc/specification.md)
- What each check protects: [doc/characteristics.md](doc/characteristics.md)
- How the thresholds were chosen: [doc/calibration.md](doc/calibration.md)
- Decision on dependency rules: [doc/decisions/dependency-rules.md](doc/decisions/dependency-rules.md)
- Workflow and review criteria: [CONTRIBUTING.md](CONTRIBUTING.md)
