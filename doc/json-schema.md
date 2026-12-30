# JSON format (schemaVersion 1)

This is the output of `dart_ratchet check --format json`. Adding a field does not change `schemaVersion`; removing one or changing its meaning raises it. An unknown `schemaVersion` gives exit code 2.

Sample: [test/fixtures/report.json](../test/fixtures/report.json)

| Field | Description |
| --- | --- |
| `tool` | Name and version of the CLI |
| `summary.passed` | Whether the check passed |
| `summary.errors` / `warnings` | Number of `new` and `worsened` findings. `existing` is not included |
| `summary.existing` | Number of accepted existing violations |
| `summary.improved` | Number of entries better than the baseline; always 0 without a baseline file. If it is 1 or more, `dart_ratchet baseline` can update the reference |
| `summary.files` / `excludedFiles` | Number of files measured / number left out by `exclude` or detected as generated code |
| `summary.suppressed` | Number of items removed by suppression comments |
| `metrics[]` | All metrics, in registration order. Disabled ones are included with `enabled: false` |
| `suppressions[]` | The suppression comments (file, line, metrics, reason) |
| `findings[]` | Violations (see the table below) |
| `measurements[]` | All measured values. `circular-dependency` has none, only findings |
| `dependencies` | Only if `circular-dependency` is enabled. `files` has every measured file with the files it uses, and `compared` says whether they were compared with a base report |

`findings[]` and `measurements[]` are sorted by file, line, symbol and metric, in that order. Strings are compared by code unit.

| Field | Description | findings | measurements |
| --- | --- | --- | --- |
| `metric` / `file` / `symbol` | The matching key. `symbol` is empty for per-file metrics | Yes | Yes |
| `line` | Line of the declaration's name. For per-file metrics, the first occurrence. For `ignore-comment`, occurrences are on the line of code the comment belongs to. For `circular-dependency`, always 1 | Yes | Yes |
| `value` | Current value | Yes | Yes |
| `before` | Value at the base commit, or `null` if unknown | Yes | Yes |
| `occurrences` | Lines where a per-file metric occurs | Yes | Yes |
| `details` | Reasons for the value (such as the member names in each LCOM4 group) | Yes | Yes |
| `threshold` | The threshold. `null` for metrics that track increases | Yes | |
| `baseline` | The reference value used for the verdict, or `null` if there is none | Yes | |
| `severity` | `error` or `warning` | Yes | |
| `status` | `new`, `worsened` or `existing` | Yes | |

## symbol

The forms are `f` / `C.m` / `C.m=` (setter) / `C.unary-` / `C.new` and `C.named` (constructors) / `extension on T.m` and `extension<T> on List<T>.m` (unnamed extensions).

If names still collide, `#2` and so on is added in order of appearance. This happens only when unnamed extensions that are identical down to their type arguments have members with the same name. Removing one of them can then match the other to the wrong declaration. Naming the extension avoids this.

## hotspots (schemaVersion 1)

This is the output of `dart_ratchet hotspots --format json`. Its `schemaVersion` is separate from the one for `check`.

| Field | Description |
| --- | --- |
| `tool` | Name and version of the CLI |
| `files` / `excludedFiles` | Number of files measured / number left out by `exclude` or detected as generated code |
| `shallow` | `true` if only part of the history was read because the clone is shallow |
| `since` | The `--since` date, or `null` if not given |
| `hotspots[]` | Highest score first, ties ordered by path, up to the `--top` count |
| `hotspots[].file` | Path relative to the root |
| `hotspots[].changes` | Number of changes |
| `hotspots[].complexity` | Total cyclomatic complexity of the file |
| `hotspots[].score` | `changes` × `complexity` |

## modules (schemaVersion 1)

This is the output of `dart_ratchet modules --format json`. Its `schemaVersion` is separate from the others. [Section 2.5 of the specification](specification.md#25-dependencies-between-modules-modules) defines the values.

| Field | Description |
| --- | --- |
| `tool` | Name and version of the CLI |
| `files` / `excludedFiles` | Number of files measured / number left out by `exclude` or detected as generated code |
| `moduleCount` | Number of modules before `--top` is applied |
| `reExportOnly` | Number of modules left out because they only re-export |
| `modules[]` | The most users × dependencies first, then the most users, then by path, up to the `--top` count |
| `modules[].module` | Directory relative to the root, `.` for the root |
| `modules[].files` | Number of files, including parts in other directories |
| `modules[].users` / `modules[].dependencies` | Number of files that depend on it / that it depends on |
| `modules[].types` / `modules[].abstractTypes` | Number of types / how many of them are abstract |
| `modules[].instability` / `abstractness` / `distance` | Rounded to 4 decimals, or `null` if there is no value |

## cycles (schemaVersion 1)

This is the output of `dart_ratchet cycles --format json`. Its `schemaVersion` is separate from the others. [Section 2.6 of the specification](specification.md#26-circular-dependencies-cycles) defines the terms.

| Field | Description |
| --- | --- |
| `tool` | Name and version of the CLI |
| `files` / `excludedFiles` | Number of files measured / number left out by `exclude` or detected as generated code |
| `cycleCount` | Number of cycles before `--top` is applied |
| `cycles[]` | The most files first, then by the path of the first file, up to the `--top` count |
| `cycles[].files[]` | Paths relative to the root, sorted |
| `cycles[].dependencies[]` | Every dependency among these files, sorted by `file`, then `next` |
| `cycles[].dependencies[].file` / `next` | The file that uses the names / the file that declares them |
| `cycles[].dependencies[].uses[]` | The names, sorted |
| `cycles[].loops[]` | Files in the order in which each depends on the next. The last one depends on the first |
