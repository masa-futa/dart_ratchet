# dart_ratchet

A CLI and GitHub Action that measures Dart / Flutter code quality and fails CI **only on regressions**.

> Early release: anything may change before 1.0. Not yet published to pub.dev or the GitHub Marketplace.

## CLI

```console
$ dart pub global activate --source git https://github.com/masa-futa/dart_ratchet.git --git-ref v0.1.0
$ dart_ratchet check       # measure and judge
$ dart_ratchet baseline    # accept today's violations
$ dart_ratchet hotspots    # list complex files that change often
```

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
      - uses: masa-futa/dart_ratchet@v0.1.0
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
- How the thresholds were chosen: [doc/calibration.md](doc/calibration.md)
- Decision on dependency rules: [doc/decisions/dependency-rules.md](doc/decisions/dependency-rules.md)
- Workflow and review criteria: [CONTRIBUTING.md](CONTRIBUTING.md)
