# Contributing

Write code, docs, commits, issues and pull requests in English.

Each issue goes through these steps, in order.

1. **Plan** — comment on the issue with the files to change, the behavior and the tests
2. **Plan review** — done by a different AI sub-agent from the one that wrote the plan
3. **Implementation** — includes tests
4. **PR** — add `Closes #<number>` and say what you verified
5. **PR review** — done by a different AI sub-agent from the one that wrote the code
6. **Merge** — squash merge once the findings are resolved and CI passes

## What reviewers check

- **Requirements**: does it meet the [specification](docs/specification.md) and the issue's completion criteria? Does it add behavior that is not in the specification?
- **Quality**: are there wrong verdicts, inputs that crash it, or missing tests? Were expected values worked out by hand rather than copied from the implementation's output?
- **Constraints**: does it respect the "Constraints" section of the specification? Is the output deterministic? Are permissions minimal?
- **Official documentation**: does it follow the official documents below?

Label each finding `must` (no merge until it is fixed) or `should` (fix it, or write down why not), and cite the evidence as `file:line`.

## Official documentation we rely on

- [Package layout](https://dart.dev/tools/pub/package-layout) / [pubspec](https://dart.dev/tools/pub/pubspec) / [pub global](https://dart.dev/tools/pub/cmd/pub-global)
- [Effective Dart](https://dart.dev/effective-dart)
- [analyzer changelog](https://pub.dev/packages/analyzer/changelog)
- [test JSON reporter](https://github.com/dart-lang/test/blob/master/pkgs/test/doc/json_reporter.md)
- [Action metadata](https://docs.github.com/en/actions/reference/workflows-and-actions/metadata-syntax)
- [Using Actions securely](https://docs.github.com/en/actions/reference/security/secure-use)
- [Workflow commands](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands)

## Checking locally

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
```
