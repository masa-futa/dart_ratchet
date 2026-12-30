# How the thresholds were chosen

This records how we checked the `recommended` defaults against measurements of 6 public repositories (as of December 30, 2026). We measured the `lib` of every package in each repository, including examples and tools, with LCOM4 enabled too. We left out `build`, `bricks` and `templates` directories, and files caught by the default `exclude` or detected as generated code.

```yaml
# quality.yaml
metrics:
  lcom4: true
```

```console
$ dart_ratchet check --root <repository> --config quality.yaml --format json <lib of each package>
```

## Distribution

Each cell is "95th percentile / 99th percentile / maximum / share over the threshold". The threshold is in parentheses in the column heading.

| Repository | Files | Cyclomatic complexity (15) | Nesting (4) | Lines (50) | Parameters (5) | LCOM4 (1) |
| --- | --- | --- | --- | --- | --- | --- |
| [masa-futa/scenario_patrol](https://github.com/masa-futa/scenario_patrol/tree/f305ffa) | 89 | 11 / 23 / 59 / 2.7% | 2 / 4 / 6 / 0.2% | 33 / 86 / 227 / 2.9% | 4 / 6 / 17 / 1.7% | 1 / 2 / 2 / 3.5% |
| [masa-futa/flutter_boiler_template](https://github.com/masa-futa/flutter_boiler_template/tree/4e5e58b) | 73 | 3 / 6 / 6 / 0.0% | 1 / 2 / 2 / 0.0% | 25 / 34 / 81 / 0.6% | 4 / 22 / 22 / 1.3% | 1 / 1 / 1 / 0.0% |
| [VeryGoodOpenSource/very_good_cli](https://github.com/VeryGoodOpenSource/very_good_cli/tree/dda8621) | 92 | 6 / 11 / 15 / 0.0% | 2 / 3 / 4 / 0.0% | 41 / 98 / 226 / 3.1% | 6 / 22 / 26 / 5.5% | 1 / 1 / 1 / 0.0% |
| [felangel/bloc](https://github.com/felangel/bloc/tree/57a0226) | 299 | 5 / 8 / 15 / 0.0% | 1 / 2 / 4 / 0.0% | 25 / 40 / 107 / 0.6% | 3 / 6 / 12 / 1.4% | 1 / 2 / 2 / 1.2% |
| [rrousselGit/riverpod](https://github.com/rrousselGit/riverpod/tree/eefce89) | 296 | 9 / 20 / 217 / 1.6% | 2 / 4 / 8 / 0.3% | 38 / 81 / 828 / 2.8% | 5 / 7 / 19 / 2.8% | 2 / 3 / 3 / 5.3% |
| [flutter/samples](https://github.com/flutter/samples/tree/6e54d90) | 308 | 3 / 8 / 33 / 0.4% | 1 / 2 / 3 / 0.0% | 49 / 92 / 384 / 4.7% | 3 / 6 / 10 / 1.1% | 1 / 2 / 3 / 4.6% |

## Decisions

- **Cyclomatic complexity 15, nesting 4 (error)**: at most 3% were over, and 3 of the 6 repositories had none. The baseline keeps existing violations from failing, so these stay as they are
- **Lines 50, parameters 5 (warning)**: at most 6% were over. Those over the parameter limit include constructors of classes that just group values. Warnings do not fail the check, so there is no exception for them
- **LCOM4 (disabled by default)**: as described below, many warnings missed the mark. To use it, write `lcom4: true` in `quality.yaml`

## Evaluating LCOM4

Before measuring, we set the condition for enabling it: at least 70% of 20 randomly chosen warnings had to be worth considering. An AI reviewer read the code of each class and judged them one at a time.

With the first version of the rules, 9–41% of the measured classes got a warning (224 in total across the 6 repositories). Of those, 97 were generated code without a name such as `.g.dart`. Most of the rest were methods that use no fields, or getters that only read a value, counted as separate groups.

So we changed the rules to count only groups that contain both a field and a method, and to recognize generated code by its leading comment. Warnings fell to 0–5% (22 in total). Of 20 chosen from those 22, 3 (15%) were worth considering. Without copies of the same class, it was 3 of 17.

These were the main reasons the others missed the mark.

| Cause | Count |
| --- | --- |
| Connected through a constructor or initializer | 7 |
| Small class with values and checks on them | 4 |
| Called from a superclass or a delegate | 3 |
| State or cleanup of the same thing | 2 |
| Unused field | 1 |

Counting connections through constructors would probably remove the 7, but only 3 of the remaining 13 would be worth considering. Some causes cannot be told apart from syntax alone, so we stopped adding rules here.

<details><summary>The 20 judgments</summary>

Rows that give only a cause missed the mark.

| | Class | Repository | Judgment |
| --- | --- | --- | --- |
| 1 | [_MyAppState](https://github.com/flutter/samples/blob/6e54d90/web_embedding/ng-flutter/flutter/lib/main.dart#L22) | flutter/samples | Constructor or initializer |
| 2 | [_Change](https://github.com/felangel/bloc/blob/57a0226/packages/replay_bloc/lib/src/change_stack.dart#L70) | felangel/bloc | Small value and its checks |
| 3 | [EmitContext](https://github.com/masa-futa/scenario_patrol/blob/f305ffa/packages/scenario_patrol_generator/lib/src/emitter/emit_context.dart#L8) | masa-futa/scenario_patrol | **Worth considering**: import management and numbering could be split |
| 4 | [ExternalProviderSubscription](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod/lib/src/core/provider_subscription.dart#L352) | rrousselGit/riverpod | Inheritance or delegation |
| 5 | [ProviderSubscriptionImpl](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod/lib/src/core/provider_subscription.dart#L89) | rrousselGit/riverpod | State of the same thing |
| 6 | [CounterModel](https://github.com/flutter/samples/blob/6e54d90/add_to_app/plugin/flutter_module_using_plugin/lib/main.dart#L38) | flutter/samples | Constructor or initializer |
| 7 | [LegacyApiPolicy](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/internal_lint/lib/src/legacy_api.dart#L19) | rrousselGit/riverpod | Small value and its checks |
| 8 | [_FindNestedDependency](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod_lint/lib/src/lints/provider_dependencies.dart#L52) | rrousselGit/riverpod | Inheritance or delegation |
| 9 | [IncludeSite](https://github.com/masa-futa/scenario_patrol/blob/f305ffa/packages/scenario_patrol_generator/lib/src/resolver/flows.dart#L55) | masa-futa/scenario_patrol | Small value and its checks |
| 10 | [EvalFactory](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod_devtool_core/lib/src/vm_service/eval.dart#L42) | rrousselGit/riverpod | **Worth considering**: the serialization queue could be split out |
| 11 | [_Site](https://github.com/rrousselGit/riverpod/blob/eefce89/tools/repo_checks/lib/src/link_check.dart#L323) | rrousselGit/riverpod | Constructor or initializer |
| 12 | [CounterModel](https://github.com/flutter/samples/blob/6e54d90/add_to_app/prebuilt_module/flutter_module/lib/main.dart#L27) | flutter/samples | Constructor or initializer |
| 13 | [LinkPolicy](https://github.com/rrousselGit/riverpod/blob/eefce89/tools/repo_checks/lib/src/link_check.dart#L18) | rrousselGit/riverpod | Small value and its checks |
| 14 | [_FunctionalProviderView](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod/lib/src/core/provider/functional_provider.dart#L103) | rrousselGit/riverpod | Inheritance or delegation |
| 15 | [SimpleDatabase](https://github.com/flutter/samples/blob/6e54d90/background_isolate_channels/lib/simple_database.dart#L65) | flutter/samples | State of the same thing |
| 16 | [CounterModel](https://github.com/flutter/samples/blob/6e54d90/add_to_app/fullscreen/flutter_module_fullscreen/lib/main.dart#L27) | flutter/samples | Constructor or initializer |
| 17 | [_Utils](https://github.com/rrousselGit/riverpod/blob/eefce89/tools/dart_mutant/lib/src/remove_widget.dart#L256) | rrousselGit/riverpod | Constructor or initializer |
| 18 | [_SliverVariableTreeState](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod_devtool/lib/src/state_inspector/inspector.dart#L182) | rrousselGit/riverpod | Unused field |
| 19 | [CounterModel](https://github.com/flutter/samples/blob/6e54d90/add_to_app/android_view/flutter_module_using_plugin_android_view/lib/main.dart#L39) | flutter/samples | Constructor or initializer |
| 20 | [IdCatalog](https://github.com/masa-futa/scenario_patrol/blob/f305ffa/packages/scenario_patrol_generator/lib/src/resolver/id_catalog.dart#L39) | masa-futa/scenario_patrol | **Worth considering**: a read-only catalog also keeps usage records |

</details>
