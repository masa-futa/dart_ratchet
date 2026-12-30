# Dependency rules: use a separate tool, not dart_arch_test

Decided on 2026-12-30, after trying the packages on Dart 3.14.0 and Flutter 3.50.0.

## Decision

- Do not recommend `dart_arch_test`.
- Do not build layer and cycle rules into the CLI for now.
- Keep `report --arch-tests` as it is. It reads the JSON output of any test that checks dependency rules, so it does not depend on one package.

## Why not dart_arch_test 0.3.1

It works for basic cases: it found a real layer violation in the `compass_app` sample, and `report --arch-tests` read its results. Three problems rule it out.

1. **It does not install next to a current `test`.** It needs `analyzer` below 12, while `test` 1.31.2 and later need 13 or newer. Installing it holds back other packages too.
2. **It ignores `export`.** In very_good_cli it reported no cycles, although `lib/src/commands/create/commands/commands.dart` and the `dart_cli.dart` beside it depend on each other through an export.
3. **Mistakes pass silently.** A mistyped pattern, or an import that cannot be resolved, counts as success.

Its last release was on 2026-03-12.

## Why not build it in

Finding the violations is small: a 63-line prototype using only `analyzer` parsing found the cases above. The configuration format, baseline keys and output are the larger part, and an external tool already covers the need.

Reconsider when one of these is needed: comments on the import at fault, an exact count of violations in the summary (it now counts failed tests), or a replacement for a tool that is no longer maintained.

## Alternatives tried

| | dart_arch_test 0.3.1 | heimdall_test 0.13.0 | arch_guard 1.36.2 |
| --- | --- | --- | --- |
| Works with `test` 1.34.0 | No | Yes | Yes |
| Layer violation through `export` | Missed | Missed | Found |
| Cycle through `export` | Missed | Found | Found |
| Mistyped pattern | Passes | Fails | Warns; fails with `strict` |
| `report --arch-tests` | Works | Works | Works, through `expectArchitecture()` |

`arch_guard` did best, but its repository dates from July 2026 and has one maintainer. Treat it as an example, not a requirement.

Layer rules are checked only if `arch_guard.yaml` defines them. Without that file only cycles are checked, and layer violations pass, even with `strict: true`.

```yaml
# arch_guard.yaml
layers:
  domain:
    patterns: ["lib/domain/**"]
    allowed_imports: [domain]
  data:
    patterns: ["lib/data/**"]
    allowed_imports: [domain, data]
```

```dart
import 'package:arch_guard/testing.dart';
import 'package:test/test.dart';

void main() {
  test('dependency rules', () => expectArchitecture(strict: true));
}
```

```console
$ dart test --file-reporter=json:arch.json test/architecture_test.dart
$ dart_ratchet report --input check.json --arch-tests arch.json
```

## Limits of this evaluation

Three real codebases, macOS only, one or two runs each. The alternatives were tried on the same cases, not reviewed in full.
