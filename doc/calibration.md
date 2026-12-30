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

## Evaluating the dependency values

The `modules` command shows instability (I), abstractness (A) and the distance from the main sequence (D). Before building it, we checked on the same 6 repositories which of the values help to find code worth changing. An AI reviewer read the code of each module and its users, and decided whether a change such as splitting it or reversing a dependency was worth considering.

| How the modules were chosen | Worth considering |
| --- | --- |
| 20 at random out of 57 with D ≥ 0.7 | 2 (10%) |
| The top 3 or 4 of each repository, in the order `modules` uses (20) | 12 (60%) |
| At random from the rest (15) | 2 (13%) |

The first group and its judgments are summarized in [issue 31](https://github.com/masa-futa/dart_ratchet/issues/31#issuecomment-8221451613). The last two groups were mixed, without telling the reviewer which was which. The samples are small, and the share differed by repository: 4 of 4 in scenario_patrol and riverpod, none of 3 in flutter/samples.

- **D is shown but does not affect the order.** 262 of the 357 modules with types have no abstract type, so D is usually 1 − I. Small parts used from one place get D = 1.0. In the 2 that were worth considering, the reason was not a lack of abstraction
- **Users × dependencies decides the order.** Most of the reasons were directories that depend on each other, often because of one misplaced constant or helper. The command does not detect such cycles itself
- **A module is a directory.** Using the top-level directories below `lib/src` instead gave similar numbers (51 instead of 57 with D ≥ 0.7) but needs an assumption about the layout

The rules changed while we measured. The 57 modules come from a prototype that counted a file that re-exports as an ordinary file. Such files then filled the top of the list (8 of the first 20), so `modules` looks through them. Following every export credited unused files too, so only names that the user's code contains count. The 20 at the top are those of the final rules. 9 of them had already been judged in the prototype's list, and those judgments were kept. 2 more modules drawn at random are left out, because they only re-export and the final rules do not list them.

<details><summary>The 20 modules at the top</summary>

| Module | Repository | Users × dependencies | Judgment |
| --- | --- | --- | --- |
| `packages/flutter_bloc/lib/src` | felangel/bloc | 33 × 2 | Cohesive public API |
| `examples/flutter_firebase_login/packages/authentication_repository/lib/src` | felangel/bloc | 7 × 2 | Adapter with injectable dependencies |
| `packages/bloc_lint/lib/src` | felangel/bloc | 12 × 1 | **Worth considering**: one file holds the list of rules and what every rule needs |
| `packages/app/mvvm/lib/util/router` | masa-futa/flutter_boiler_template | 2 × 3 | **Worth considering**: a navigation helper next to the route table makes a cycle |
| `packages/app/mvvm/lib/screen/home` | masa-futa/flutter_boiler_template | 1 × 5 | A single screen |
| `packages/features/todo/lib/src/todo_list_tile` | masa-futa/flutter_boiler_template | 1 × 3 | A single widget |
| `packages/riverpod/lib/src` | rrousselGit/riverpod | 57 × 5 | **Worth considering**: a cycle through a file that re-exports everything |
| `packages/riverpod/lib/src/providers` | rrousselGit/riverpod | 30 × 4 | **Worth considering**: the core extends a class from here |
| `packages/riverpod_generator/lib/src` | rrousselGit/riverpod | 6 × 9 | **Worth considering**: the templates import the generator for its naming helpers |
| `packages/riverpod_devtool_core/lib/src` | rrousselGit/riverpod | 12 × 4 | **Worth considering**: the lower layer reads a UI setting |
| `desktop_photo_search/fluent_ui/lib/src` | flutter/samples | 12 × 12 | Registry, mostly generated |
| `desktop_photo_search/material/lib/src` | flutter/samples | 12 × 12 | Registry, mostly generated |
| `compass_app/app/lib/routing` | flutter/samples | 10 × 13 | Meant to know every screen |
| `packages/scenario_patrol_generator/lib/src/emitter` | masa-futa/scenario_patrol | 48 × 9 | **Worth considering**: a cycle with the resolver |
| `packages/scenario_patrol_generator/lib/src/resolver` | masa-futa/scenario_patrol | 21 × 12 | **Worth considering**: several jobs, and it imports upper layers |
| `packages/scenario_patrol_generator/lib/src/config` | masa-futa/scenario_patrol | 15 × 7 | **Worth considering**: a cycle with the schema because of one constant |
| `packages/scenario_patrol_generator/lib/src` | masa-futa/scenario_patrol | 6 × 16 | **Worth considering**: imports a helper from the CLI |
| `lib/src/cli` | VeryGoodOpenSource/very_good_cli | 10 × 3 | **Worth considering**: the test runner could be split out |
| `lib/src` | VeryGoodOpenSource/very_good_cli | 11 × 2 | **Worth considering**: a cycle with the commands because of one constant |
| `lib/src/commands/create/templates` | VeryGoodOpenSource/very_good_cli | 17 × 1 | The abstraction the templates depend on |

</details>

## Evaluating circular dependencies

Before building the `cycles` command, we looked for cycles in the same 6 repositories, between files and between directories. An AI reviewer read the code of each cycle and decided whether breaking it was worth it. 3 of the 42 cycles were copies of others in flutter/samples and were judged once.

| | Found | Judged | Worth breaking |
| --- | --- | --- | --- |
| Between files | 21 | 20 | 11 (55%) |
| Between directories | 21 | 19 | 5 (26%) |

- **Only a list, no warning.** 55% is below the 70% we required for LCOM4
- **Only files.** 4 of the 5 directory cycles worth breaking show the same problem as a file cycle. Most of the others come from a directory that holds the entry point next to shared files
- **No advice on what to remove.** Proposing the fewest imports was right for only 2 of the 11 file cycles. Usually one small declaration has to move, and then the import in the other direction goes away. So `cycles` shows the names in every direction
- **Size does not help to choose.** 6 of 13 cycles of two files were worth breaking, and 5 of 7 larger ones. The numbers are too small for a limit

The prototype counted every import. 2 of the 20 file cycles were not real, so `cycles` counts an import only if the code uses a name it makes visible. With this rule, both are gone, the largest cycle in riverpod shrinks from 8 files to the 3 that matter, and all 11 worth breaking are still found: 19 cycles in total.

The samples are small, and the large cycles were not read in full.

<details><summary>The 20 file cycles, as the prototype found them</summary>

| Repository | Files | Number | Judgment |
| --- | --- | --- | --- |
| VeryGoodOpenSource/very_good_cli | `command_runner.dart`, `commands/update.dart` … in `lib/src` | 10 | **Worth breaking**: one constant, and a runner that builds what registers it |
| felangel/bloc | `app_localizations.dart`, `app_localizations_en.dart` in `examples/flutter_todos/lib/l10n` | 2 | Generated type and its variants |
| felangel/bloc | `bloc.dart`, `bloc_observer.dart` in `packages/bloc/lib/src` | 2 | Type and its observer |
| felangel/bloc | `analysis_options.dart`, `env.dart` in `packages/bloc_lint/lib/src` | 2 | **Worth breaking**: one function makes a low-level file know a parser |
| felangel/bloc | `lint_rule.dart`, `linter.dart` … in `packages/bloc_lint/lib/src` | 11 | Rules and their registry |
| flutter/samples | `main.dart`, `main_development.dart` in `compass_app/app/lib` | 2 | **Worth breaking**: the app widget is in an entry point |
| flutter/samples | `model/search.dart`, `serializers.dart` … in `desktop_photo_search/material/lib/src` | 13 | Value classes and their registry |
| flutter/samples | `author.dart`, `book.dart` in `navigation_and_routing/lib/src/data` | 2 | Two-way model |
| masa-futa/flutter_boiler_template | `screen/home/home_screen.dart`, `util/router/app_router.dart` in `packages/app/mvvm/lib` | 2 | **Worth breaking**: a screen imports the route table for one helper |
| masa-futa/scenario_patrol | `config/config.dart`, `emitter/emit_context.dart` … in `packages/scenario_patrol_generator/lib/src` | 50 | **Worth breaking**: constants in upper layers, such as `schemaPath` |
| masa-futa/scenario_patrol | `en_messages.dart`, `messages.dart` in `packages/scenario_patrol_generator/lib/src/validator` | 2 | Type and its variants |
| rrousselGit/riverpod | `screens/home.dart`, `widgets/search_bar.dart` in `examples/marvel/lib/src` | 2 | **Worth breaking**: a widget imports a screen for its providers |
| rrousselGit/riverpod | `detail.dart`, `search.dart` in `examples/pub/lib` | 2 | Not real: only in a doc comment |
| rrousselGit/riverpod | `common/listenable.dart`, `core/persist.dart` … in `packages/riverpod/lib/src` | 8 | **Worth breaking**: a typedef in the framework, and a core class that needs a provider |
| rrousselGit/riverpod | `riverpod_annotation.dart`, `src/riverpod_annotation.dart` in `packages/riverpod_annotation/lib` | 2 | Not real: imports its own package's main file |
| rrousselGit/riverpod | `frame_view.dart`, `frames.dart` in `packages/riverpod_devtool/lib/src` | 2 | **Worth breaking**: a theme color in a view |
| rrousselGit/riverpod | `elements.dart`, `frames.dart` in `packages/riverpod_devtool_core/lib/src` | 2 | Two parts of one concept |
| rrousselGit/riverpod | `inspector.dart`, `package_name_provider.dart` … in `packages/riverpod_devtool_core/lib/src` | 3 | **Worth breaking**: the lower layer reads a UI setting |
| rrousselGit/riverpod | `riverpod_generator.dart`, `templates/family.dart` … in `packages/riverpod_generator/lib/src` | 6 | **Worth breaking**: the templates import the generator for its naming helpers |
| rrousselGit/riverpod | `wrap_with_consumer.dart`, `wrap_with_provider_scope.dart` in `packages/riverpod_lint/lib/src/assists/wrap` | 2 | **Worth breaking**: two siblings hold each other's shared code |

</details>
