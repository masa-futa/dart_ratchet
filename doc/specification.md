# Specification

This document is the source of truth for the requirements. Change it through a pull request.

## 1. Goals

- The verdict is the same whether you run the tool locally, in CI or from an AI agent
- Existing violations can be accepted, so that only new regressions fail
- Each project can disable metrics and change thresholds
- The comment alone tells whoever opened the PR what to fix

**Out of scope**: warnings in the editor, metrics added from outside, Swift / Kotlin, duplicate code, unused code, mutation testing, AI-written review text.

## 2. Metrics

A value is a violation when it is over the threshold. [calibration.md](calibration.md) explains how the thresholds were chosen.

| id | Aspect | Unit | Threshold | severity |
| --- | --- | --- | --- | --- |
| `cyclomatic-complexity` | Complexity | Function | 15 | error |
| `max-nesting` | Complexity | Function | 4 | error |
| `function-lines` | Size | Function | 50 | warning |
| `parameter-count` | Size | Function | 5 | warning |
| `lcom4` (disabled by default) | Cohesion | Class | 1 | warning |
| `circular-dependency` (disabled by default) | Dependencies | Cycle | New or larger than at the base commit (2.7) | warning |
| `null-assertion` | Type and null safety | File | Any increase over the reference | warning |
| `type-cast` | Type and null safety | File | Any increase over the reference | warning |
| `explicit-dynamic` | Type and null safety | File | Any increase over the reference | warning |
| `ignore-comment` (disabled by default) | Silenced diagnostics | File | Any increase over the reference | warning |

Change frequency (number of changes × cyclomatic complexity) does not affect the verdict. The `hotspots` command lists the top files (2.4). Neither do the dependencies between directories, which the `modules` command lists (2.5), and the full list of files that depend on each other in a circle, which the `cycles` command shows (2.6).

**Which metrics are offered.** A new metric is measured on public repositories first. It is enabled by default only if at least 70% of a sample of its warnings is worth a look. Below that, it can be offered disabled by default if a concrete use can be named and syntax alone gives a count that can be checked by hand; calibration.md then gives the measured share and when not to use it. What `dart analyze` already reports is not offered.

### 2.1 What counts as a function

- Each top-level function, method, getter, setter, operator and constructor is one unit
- A primary constructor is one unit made of its declaration and its body (`this { }`)
- For abstract and external declarations, only the parameter count is measured
- Local functions and closures count toward the unit that contains them
- The initializer of a top-level variable or field is also one unit, named after the variable, if it contains a function expression (a Riverpod provider, for example). Its parameter count is not measured. In a combined declaration such as `final a = …, b = …;`, only the part from each name onward is measured

### 2.2 How values are counted

- **Cyclomatic complexity**: start at 1 and add one for each `if` (including collection if), `for` (including collection for), `while`, `do`, `catch` (including clauses with only `on`), `case` (including those in switch expressions), `?:`, `&&`, `||`, `??` and `??=`. `default`, and a `_` case with neither a type nor a `when`, do not count. `?.`, `when`, and `||` and `&&` in patterns do not count either, but operators such as `&&` inside a `when` condition do. Consecutive `case`s that share a body count one each
- **Nesting depth**: the deepest nesting of `if`, `for`, `while`, `do`, `switch` and `try`. Collection if / for and switch expressions also count. `else if` does not add a level, in collections either. A closure does not add a level, but it keeps the depth of the code around it
- **Function length**: the number of lines in the declaration that contain a token. Blank lines, comment-only lines, doc comments and annotations do not count. A multi-line string counts every line it spans
- **Parameter count**: positional and named parameters together
- **`!`**: the postfix `!` and null-assert patterns. **`as`**: cast expressions and cast patterns, but not `as` in imports. **`dynamic`**: the type where it is written explicitly
- **Silenced diagnostics**: the names in `// ignore:` and `// ignore_for_file:` comments, so `// ignore: a, b` is 2. Both kinds count the same
  - The form is the one `dart analyze` accepts: `ignore:` after two or more slashes, `ignore_for_file:` after exactly two, with only spaces before the word. `type=lint` and `plugin/name` are names
  - The first name counts whatever text follows it. A later one does not count if a word follows, and reading stops at the first item that is not a name. So `a, b -- reason` is 2 and `a, from riverpod` is 1, although the analyzer also reads `from` as a name. For the same reason `a, b reason` is 1. `not public` is 1
  - Text in strings, `/* */` comments and YAML files do not count
  - The line is that of the code the comment belongs to: its own line after code, otherwise the next line of code
- Complexity and nesting ignore everything inside annotations

### 2.3 LCOM4

LCOM4 connects methods that use the same field and methods that call each other, then counts the separate groups that remain.

- Classes and mixins are measured. Constructors, static methods and abstract methods are not counted
- Fields are the non-static fields, plus primary constructor parameters marked `final` or `var`
- Only the forms `x` and `this.x` count as using the class's own member. An `x` hidden by a parameter or local variable, `other.x` and `super.x` do not. Operator calls such as `this[i]` and `this + a` do not count as calls between methods either
- A getter and setter with the same name count as one member, as do a field and its setter
- Only groups that contain both a field and a method other than a getter or setter are counted, because a getter that returns a constant, a getter that only reads a field, and a method that uses no fields are not things you could split out
- Subclasses of `StatelessWidget`, data classes, classes without fields, and generated code are excluded
- A data class is a class with no instance methods other than `==`, `hashCode`, `toString`, `copyWith`, `toJson` and `props`. These methods are not counted in other classes either
- Parsing alone cannot see inherited fields. Names listed in `shared-fields` (such as `state`) are treated as fields

### 2.4 Change frequency (`hotspots`)

`dart_ratchet hotspots [--top 10] [--since YYYY-MM-DD] [--format text|json] [--output file]` lists files from the highest score down.

- Score = number of changes × total cyclomatic complexity of the file. Ties are ordered by path
- The number of changes is the number of non-merge commits in the current branch's history that touched the file. History from before a rename is not included
- `--since` counts only commits whose commit date is at or after 00:00 UTC on that day. It accepts 1970 through 2099
- The scope is `paths` and `exclude` from the configuration. Complexity is measured even if `cyclomatic-complexity` is disabled, and suppression comments have no effect
- Files that no longer exist, files with no commits in the period, and files with no function to measure complexity on are not listed
- Files whose exact name is not in Git's records are reported on stderr. They may be untracked, or differ in letter case or in how accented characters are encoded
- Git 2.37 or later is required
- In a shallow clone, a note on stderr says that only part of the history was read
- The exit code is 0. It is 2 for errors such as a directory that is not a Git repository, a repository with no commits, or a configuration or syntax error

### 2.5 Dependencies between modules (`modules`)

`dart_ratchet modules [--top 10] [--format text|json] [--output file]` lists the directories that many files use and that depend on many files. A change there is both likely to be needed and likely to spread.

- **Module**: a directory that directly contains measured files, `.` for the root. Subdirectories are separate modules. A part belongs to the module of its library, even from another directory
- **Dependency**: an `import` or `export` of a measured file in another module, including every branch of a conditional one. `part`, `dart:` libraries, packages outside the root and files that are not measured do not count
- **Re-export-only file**: a file with no declarations, at least one `export`, and no directives other than `library`, `import` and `export`. Whoever imports it depends on the files behind it, through any number of exports, that declare a public name the importing code contains. Names declared in a generated part count too. Whoever exports it depends on every file behind it, or on those that declare a name in its `show`. It is not a user itself. Modules made only of such files are not listed, only counted
- `package:` URIs lead to `lib` of the package with that name, among the `pubspec.yaml` files between the measured files and the root. If several share the name, the package that contains the importing file is used; otherwise the dependency does not count. A `pubspec.yaml` that is broken or has no name is ignored

| Value | Definition |
| --- | --- |
| Users (Ca) | Number of files outside the module that depend on it |
| Dependencies (Ce) | Number of files the module imports or exports that lead to another module. A re-export-only file counts as one |
| Instability (I) | Ce / (Ca + Ce) |
| Abstractness (A) | `abstract` and `sealed` classes / all classes, mixins, enums and extension types |
| Distance from the main sequence (D) | \|A + I − 1\| |

- A ratio without a value is shown as `n/a`, and as `null` in JSON: I if there are neither users nor dependencies, A if there are no types, D if either is missing
- The order is users × dependencies, then users, both from the highest, then path. The ratios do not affect it, because [a high D rarely pointed at a problem](calibration.md#evaluating-the-dependency-values)
- **Limits**: names are compared as text, so a user may be counted for an unrelated declaration with the same name. The operators of an extension, and names behind a `show` or `hide` inside a re-export-only file, are not checked. In Dart every class can be implemented, so A is lower than how replaceable the code really is
- The scope is `paths` and `exclude` from the configuration. Suppression comments have no effect
- The exit code is 0. It is 2 for errors, such as a configuration or syntax error

### 2.6 Circular dependencies (`cycles`)

`dart_ratchet cycles [--top 10] [--format text|json] [--output file]` lists files that depend on each other in a circle, and the names that connect them. Often one constant or helper is in the wrong file.

- **Dependency**: file A depends on file B if the code of A contains a public name that B declares, and an import of A makes that name visible, directly or through any number of exports. This is stricter than in 2.5
  - `show` and `hide` are applied, on the import and on each export on the way. Naming something in `show` is not a use, and neither is a doc comment or an export
  - A member of an extension is visible if the extension is
  - With a prefix, the name has to be written after it. Without one, a name that A declares itself does not count. Members of extensions need neither rule
  - Every branch of a conditional import counts. Parts belong to their library, and names declared in a generated part count. `package:` URIs are resolved as in 2.5
- **Cycle**: a largest group of 2 or more files that all reach each other. The order is the number of files from the highest, then the path of the first file
- **Loop**: one way around inside a cycle. It starts at its first file by path. The shortest loop is listed first, its dependencies are set aside, and this repeats until no loop is left. Of several shortest ones, the one whose list of paths comes first is taken
- Without the dependencies of its loops, a cycle would be gone, but the loops need not pass through every file, and another choice of loops can be just as valid. They help to read the cycle and do not say what to remove
- The text shows up to 5 loops for each cycle and 3 names for each step, and how many more there are. JSON has everything
- **Limits**: names are compared as text, so an unrelated name can connect two files. Using only the operators of an extension, or inherited members without naming the type, does not. Exports are not followed through files that are not measured, such as generated ones, and a name used only in a generated part does not count. Two `show` on one import are read as one. [Many cycles are fine as they are](calibration.md#evaluating-circular-dependencies), such as a type and its variants
- The scope is `paths` and `exclude` from the configuration. Suppression comments have no effect
- The exit code is 0. It is 2 for errors, such as a configuration or syntax error

### 2.7 New circular dependencies (`circular-dependency`)

Compares the cycles of this commit with those of the base commit, and warns about the ones that are new or larger in a way that is [often worth a look](calibration.md#evaluating-new-circular-dependencies). A dependency and a cycle are defined as in 2.6, except that names declared only in generated parts do not count: generated files that are not committed are missing when the base commit is measured.

- **When it warns**: for each cycle whose files were not all in one cycle before, if
  1. no file in it is new, or
  2. it shares no file with an earlier cycle and has 3 or more files
- So a new file that joins a cycle does not warn, nor does one that connects two cycles, nor a cycle of two files if one of them is new
- **New file**: one that was not measured at the base commit. A file that is gone and one that is new count as the same file if exactly these two share an ending of their paths, such as `home/view.dart`. Longer endings are matched first, and matched files are left out of the next step
- **Value**: the number of files in the cycle. The value before is the largest number of them that were in one cycle, or 0 if fewer than 2 were
- **Place**: there is one finding per cycle, on line 1 of the first file, by path, whose new dependency helped to cause it. The detail is the shortest way around through that dependency, with up to 3 names for each step
- **Reference**: always the report given with `--base-report`, never the baseline file. If there is none, or the metric was off when it was made, the metric is not judged, and the output says so. A change that is merged is not reported again
- With paths, `check` sees only a part of the dependencies, so the metric is off and listed as disabled. `--only circular-dependency` with paths is an error
- It cannot be suppressed: `// quality:ignore circular-dependency` is an error
- **Limits**: those of 2.6. Generated libraries that are not committed, such as the output of `flutter gen-l10n`, look new in every pull request if they exist when `check` runs; leave them out with `exclude`. A new export can also connect files that the pull request does not change; no comment is posted on those, but the summary shows the finding

## 3. Configuration (`quality.yaml`)

```yaml
extends: recommended
paths: [lib, bin]
exclude:
  - "**/*.g.dart"
metrics:
  cyclomatic-complexity:
    threshold: 15
    severity: error
  max-nesting: false
  lcom4:
    threshold: 1
    severity: warning
    ignore-extends: [StatelessWidget]
    shared-fields: [state]
```

- A file is treated as if it matched `exclude` when a comment before the first code contains `GENERATED` and either `DO NOT MODIFY` or `DO NOT EDIT`, on the same line or on adjacent comment lines (blank lines between them are ignored). Case is ignored. In `///` comments they must be on the same line. Text that says `NOT GENERATED` does not count
- Hidden directories, a `build` directory next to a `pubspec.yaml`, and links inside directories are not read. If there is no file to measure, the exit code is 2
- Without a configuration file, `recommended` is used. `exclude` adds to the preset, while `paths` and the settings of each metric replace the preset's values with the ones you write. `exclude` takes globs matched against paths relative to the root; write a directory as `lib/x/**`
- If `paths` is omitted, `lib` and `bin` are measured, whichever exist. Every path listed in `paths` must exist. Paths passed to `check` take precedence
- A metric takes `true`, `false` or its settings. A metric set to `true` or given settings is measured even if it is disabled by default
- Unknown keys, unknown metrics and wrong types are configuration errors (exit code 2)
- For a one-off change, use `--only` or `--disable`. They cannot be combined. `--only` also enables metrics that the configuration disables
- To suppress a violation in code, write `// quality:ignore lcom4 -- reason`. At the end of a line it applies to that line; on a line of its own it applies to the next line of code. A per-declaration metric is suppressed if any line from the declaration's annotations to its name is targeted. Separate several metrics with commas. For a per-file metric, only the occurrences on that line are left out of the count. A missing reason, an unknown metric, or a malformed comment such as `quality: ignore` or `/* */` is an error (exit code 2)
- To suppress `ignore-comment`, write the suppression above the `// ignore:` comment; between that comment and the code, it would switch the ignore off. Before the first code of a file, one suppression covers every ignore comment there. After the last code, an ignore comment cannot be suppressed

## 4. Verdict

- A violation is a value over the threshold. For `null-assertion` and the other metrics that track increases, it is a value higher than the reference
- Values are matched by metric, file and declaration name, never by line number. Files are paths relative to the root
- The root is the first of these that applies: `--root`, the nearest ancestor that contains `quality.yaml` or a baseline, the directory where the command runs
- The reference is the baseline file if there is one, otherwise `--base-report`. With neither, only the thresholds decide. `circular-dependency` always uses `--base-report` (2.7)
- The baseline is `quality_baseline.json`. `dart_ratchet baseline` measures everything the configuration covers, with every metric it enables, and rewrites the file. Metrics with a threshold record only violations; metrics that track increases record every value of 1 or more. The PR diff shows when something was loosened. When rewriting, the command prints separate counts for entries that were added or loosened, improved or resolved, and excluded (gone because of a threshold, the configuration or a suppression comment)
- If there is a baseline file and any entries are better than it, their number and how to update are shown. Entries that disappeared because of a suppression comment or similar are not included. This never fails the check
- The statuses are as follows. `existing` does not fail the check. (b is the reference value, v is the current value)
  - Metrics with a threshold, only when v is over the threshold: `new` if there is no b or b is at or below the threshold; `worsened` if v > b; otherwise `existing`
  - Metrics that track increases: not judged without a reference. A missing b counts as 0. When v > b, the status is `new` if b is 0, otherwise `worsened`
  - A metric that was disabled when the reference was created is treated as having no reference
- When there is a baseline, `--base-report` only supplies the "Before" values and does not change the verdict, except for `circular-dependency`
- The check fails if there is at least one `new` or `worsened` violation with severity error
- `check --allow-empty` skips paths that do not exist and continues even if there is no file to measure. It is used to measure the base commit
- Exit codes: 0 means passed, 1 means failed because of violations, 2 means a configuration or runtime error

## 5. Output

- Text for people, and JSON (with a `schemaVersion`) for CI and AI
- Disabled metrics and the number of suppressions are always shown
- The format is described in [json-schema.md](json-schema.md)
- The same input gives byte-for-byte the same output. Times and absolute paths are never included. Absolute paths in text from other tools become relative paths if they are inside the root, and bare file names if they are outside it

## 6. GitHub Action

- The Action is a thin wrapper that only calls the CLI. The CLI's `report` command writes the text; the Action only posts it
- There is one summary comment per PR. It contains a hidden marker and is updated on every push
- Each check passes or fails as follows. Checks that were not supplied do not appear in the table
  - `dart analyze`: ERROR and WARNING fail. INFO is only counted
  - Tests and dependency rules: fail if there is at least one failure, if there are 0 tests, or if the test runner itself reports failure. If every test was skipped, that is not 0 tests, and the check passes
  - If a result cannot be read (the file is missing, cut short or malformed), the check does not pass. The summary is written first, then the run ends with exit code 2
- Comments on diff lines cover only the violations of quality metrics that made the check fail, in files the PR changed, up to 10. The same finding is located by its marker and updated. The comment goes on the file instead of a line when the line with the declaration's name is not in the diff, when the metric is per-file, or when the file differs between the merge result and the PR head. Comments on resolved findings are kept
- The full text output of `check` appears on the Actions run's summary page, cut at 900,000 bytes. Existing violations appear there only as a count
- The base commit is also measured, to show "Before → After"
- The results of `dart analyze`, tests and dependency rules are combined into one table
- The only permissions are `contents: read` and `pull-requests: write`
- The base commit is the first parent if the checkout is the merge result GitHub creates, and otherwise the commit where the branch forked. It is measured with the PR's configuration. A package that the PR has just added is treated as having 0 violations there
- If the base commit cannot be measured, the run continues without the "Before" values and without judging `circular-dependency` when there is a baseline, and otherwise ends with exit code 2
- When one PR measures several packages, each `working-directory` gets its own summary comment
- If the run crashes partway, the comment says that it failed, so an earlier pass is not left in place
- If comments cannot be posted, as with PRs from forks, that does not fail the run. The same summary appears on the run's summary page

## 7. Constraints

- Only `lib/src/analysis/` uses `analyzer`
- The tool is installed with `dart pub global activate`, not added to the target app's `dev_dependencies`
- `dart_arch_test` 0.3.x needs `analyzer` below 12, so it is not a dependency of this CLI. Dependency rules are checked by a separate tool whose test results are passed to `report --arch-tests` ([why](decisions/dependency-rules.md))
- Dart 3.13 or later
