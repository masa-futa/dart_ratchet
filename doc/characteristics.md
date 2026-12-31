# What each check protects

Architecture characteristics are the qualities a system needs besides its features, such as maintainability or performance. *Fundamentals of Software Architecture* by Mark Richards and Neal Ford, where the idea for this tool comes from, suggests choosing the few that matter to a project and then checking them automatically. This page helps with the second step: it says which characteristic each check protects, how much we know about its value, and what you need other tools for.

## From characteristic to check

For metrics, "fails" and "warns" say what happens by default when a change makes things worse, and "off" means disabled by default. You can change this in [`quality.yaml`](specification.md#3-configuration-qualityyaml). The results of other tools are different: an error or warning from `dart analyze`, or a failed test, fails even if it is old, and `quality.yaml` does not change that.

| Characteristic | Check | Effect | What we know |
| --- | --- | --- | --- |
| **Maintainability**: code can be read and changed safely | `cyclomatic-complexity`, `max-nesting` | Fails | How often real code is over the limit, not how often a warning is useful |
| | `function-lines`, `parameter-count` | Warns | The same |
| | `ignore-comment` | Off; warns | 40% of 20 increases were worth a look |
| | `hotspots` | Only a list | Not measured |
| **Modularity**: parts can be understood and changed on their own | `circular-dependency` | Off; warns | 71% of 21 warnings were worth a look |
| | `lcom4` | Off; warns | 15% of 20 warnings were worth a look |
| | `cycles` | Only a list | 55% of 20 cycles were worth breaking |
| | `modules` | Only a list | 60% of the 20 at the top were worth a look, 13% of 15 others |
| | Your own dependency rules, through [`arch-tests`](decisions/dependency-rules.md) | Fails | Depends on your rules |
| **Type and null safety**, a part of reliability: fewer errors at run time | `null-assertion`, `type-cast`, `explicit-dynamic` | Warns | Not measured |
| | The results of `dart analyze` and of the tests, through the GitHub Action | Fails | Depends on your lints and tests |
| **Testability**: code is easy to test, and is tested | None | | [Issue 43](https://github.com/masa-futa/dart_ratchet/issues/43) looks at test coverage. Low complexity helps, because each path needs a test |

The shares come from 6 public repositories. An AI reviewer judged the samples, which are small. [calibration.md](calibration.md) has the details.

## Example

Suppose several people work on one package, and modularity matters most to them. They want new cycles to fail the check, and keep functions simpler than the default:

```yaml
# quality.yaml
metrics:
  circular-dependency:
    severity: error
  cyclomatic-complexity:
    threshold: 10
```

`circular-dependency` compares with the base commit. The GitHub Action does this for you; [locally you need a base report](getting-started.md#4-change-the-configuration), and without one the metric is not judged. It skips some new cycles that are usually fine, and it cannot be suppressed in the code.

If you have a `quality_baseline.json`, run `dart_ratchet baseline` after you lower a threshold. Without that, functions between the new and the old limit count as new violations. Recording a new baseline also accepts everything else that got worse, so do it from the main branch, in its own pull request.

A check costs attention every time it warns. Leave out the ones that protect nothing you chose.

## Where we depart from common advice

| Common advice | What dart_ratchet does | Why |
| --- | --- | --- |
| Keep cyclomatic complexity at 10 or less | The limit is 15 | [At most 3% of the functions in each sample were over it](calibration.md#decisions), and a baseline accepts those. In all samples together, 1.2% are over 15 and 2.5% over 10. We have not compared how useful the two limits are |
| Keep modules close to the main sequence, the balance between abstractness and instability | `modules` shows the distance, and nothing judges it | [2 of 20 modules with a high distance were worth a look](calibration.md#evaluating-the-dependency-values). Most modules in our samples have no abstract type, so the distance says little more than the instability |
| Measure cohesion with LCOM | `lcom4` is off | [3 of 20 warnings were worth a look](calibration.md#evaluating-lcom4) |
| Avoid circular dependencies | `circular-dependency` is off, and only warns about new or larger cycles | [Some cycles are fine](calibration.md#evaluating-circular-dependencies), such as a type and its variants. The share of useful warnings is only just over our limit of 70% |
| Prefer weak connascence, above all between distant parts | Not measured | We tried only one kind, connascence of position. [Calls from another directory did not point at problems](https://github.com/masa-futa/dart_ratchet/issues/33) |

## What is not covered

dart_ratchet reads Dart source and Git history, and never runs your code. It does not cover:

- **Operational characteristics** such as performance, scalability and availability. Use load tests, profiling and monitoring
- **The architecture quantum**, the parts of a system that can be deployed on their own. That depends on how you deploy and on which parts call each other at run time
- **Security**. It does not look for vulnerabilities. Use tools made for that, and check your dependencies for known vulnerabilities
- **Risks and trade-offs**. These are decisions for people. Write down the important ones, for example as architecture decision records
