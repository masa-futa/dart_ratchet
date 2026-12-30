# しきい値の根拠

`recommended` の既定値を、公開リポジトリ6件(2026年12月30日時点)の実測で確かめた記録です。リポジトリ内のすべてのパッケージの `lib`(examples や tools を含む)を、LCOM4 も有効にして測りました。`build`、`bricks`、`templates` のディレクトリと、`exclude` の既定値と生成コードの判定に当たるファイルは除きました。

```yaml
# quality.yaml
metrics:
  lcom4: true
```

```console
$ dart_ratchet check --root <リポジトリ> --config quality.yaml --format json <各パッケージの lib>
```

## 分布

値は「95パーセンタイル / 99パーセンタイル / 最大 / しきい値を超えた割合」です。

| リポジトリ | ファイル数 | 循環的複雑度(15) | ネスト(4) | 行数(50) | 引数(5) | LCOM4(1) |
| --- | --- | --- | --- | --- | --- | --- |
| [masa-futa/scenario_patrol](https://github.com/masa-futa/scenario_patrol/tree/f305ffa) | 89 | 11 / 23 / 59 / 2.7% | 2 / 4 / 6 / 0.2% | 33 / 86 / 227 / 2.9% | 4 / 6 / 17 / 1.7% | 1 / 2 / 2 / 3.5% |
| [masa-futa/flutter_boiler_template](https://github.com/masa-futa/flutter_boiler_template/tree/4e5e58b) | 73 | 3 / 6 / 6 / 0.0% | 1 / 2 / 2 / 0.0% | 25 / 34 / 81 / 0.6% | 4 / 22 / 22 / 1.3% | 1 / 1 / 1 / 0.0% |
| [VeryGoodOpenSource/very_good_cli](https://github.com/VeryGoodOpenSource/very_good_cli/tree/dda8621) | 92 | 6 / 11 / 15 / 0.0% | 2 / 3 / 4 / 0.0% | 41 / 98 / 226 / 3.1% | 6 / 22 / 26 / 5.5% | 1 / 1 / 1 / 0.0% |
| [felangel/bloc](https://github.com/felangel/bloc/tree/57a0226) | 299 | 5 / 8 / 15 / 0.0% | 1 / 2 / 4 / 0.0% | 25 / 40 / 107 / 0.6% | 3 / 6 / 12 / 1.4% | 1 / 2 / 2 / 1.2% |
| [rrousselGit/riverpod](https://github.com/rrousselGit/riverpod/tree/eefce89) | 296 | 9 / 20 / 217 / 1.6% | 2 / 4 / 8 / 0.3% | 38 / 81 / 828 / 2.8% | 5 / 7 / 19 / 2.8% | 2 / 3 / 3 / 5.3% |
| [flutter/samples](https://github.com/flutter/samples/tree/6e54d90) | 308 | 3 / 8 / 33 / 0.4% | 1 / 2 / 3 / 0.0% | 49 / 92 / 384 / 4.7% | 3 / 6 / 10 / 1.1% | 1 / 2 / 3 / 4.6% |

## 決めたこと

- **循環的複雑度 15、ネスト 4(error)**: 超えたのは多くても3%で、6件中3件は0件だった。既存の違反はベースラインで失敗にならないので、変えない
- **行数 50、引数 5(warning)**: 超えたのは多くても6%。引数の超過には、値をまとめるクラスのコンストラクタも含まれる。warning は失敗にしないため、例外は設けない
- **LCOM4(既定で無効)**: 下のとおり、的外れな警告が多かった。使うときは `quality.yaml` に `lcom4: true` と書く

## LCOM4 の判定

有効にする条件を「無作為に選んだ警告20件のうち、70%以上が検討に値する」と先に決めて測りました。クラスのコードを1件ずつ読み、判定しています(判定は AI のレビュー担当)。

最初の規則では、測ったクラスの9〜41%(6件の合計で224件)が警告になりました。うち97件は、`.g.dart` などの名前を持たない生成コードです。残りの多くは、フィールドを使わないメソッドか、値を読むだけの getter が、別の塊に数えられたものでした。

そこで、フィールドとメソッドの両方を含む塊だけを数え、先頭のコメントで生成コードを見分けるように変えました。警告は0〜5%(合計22件)に減りました。この22件から選んだ20件のうち、検討に値したのは3件(15%)です。同じクラスの複製を除くと、17件中3件です。

的外れだった主な原因は次のとおりです。

| 原因 | 件数 |
| --- | --- |
| コンストラクタや初期化子でつながっている | 7 |
| 値と、その判定が並ぶ小さなクラス | 4 |
| 継承元や委譲先から呼ばれている | 3 |
| 同じ対象の状態や後始末 | 2 |
| 使っていないフィールド | 1 |

コンストラクタでのつながりを数えると7件は減る見込みですが、残りの13件で見ても検討に値するのは3件です。構文だけでは区別できない原因が残るため、規則を足すのはここで止めました。

<details><summary>20件の判定</summary>

原因だけを書いた行は「的外れ」です。

| | クラス | リポジトリ | 判定 |
| --- | --- | --- | --- |
| 1 | [_MyAppState](https://github.com/flutter/samples/blob/6e54d90/web_embedding/ng-flutter/flutter/lib/main.dart#L22) | flutter/samples | コンストラクタ・初期化子 |
| 2 | [_Change](https://github.com/felangel/bloc/blob/57a0226/packages/replay_bloc/lib/src/change_stack.dart#L70) | felangel/bloc | 小さな値と判定 |
| 3 | [EmitContext](https://github.com/masa-futa/scenario_patrol/blob/f305ffa/packages/scenario_patrol_generator/lib/src/emitter/emit_context.dart#L8) | masa-futa/scenario_patrol | **検討に値する**: import の管理と採番を分けられる |
| 4 | [ExternalProviderSubscription](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod/lib/src/core/provider_subscription.dart#L352) | rrousselGit/riverpod | 継承・委譲 |
| 5 | [ProviderSubscriptionImpl](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod/lib/src/core/provider_subscription.dart#L89) | rrousselGit/riverpod | 同じ対象の状態 |
| 6 | [CounterModel](https://github.com/flutter/samples/blob/6e54d90/add_to_app/plugin/flutter_module_using_plugin/lib/main.dart#L38) | flutter/samples | コンストラクタ・初期化子 |
| 7 | [LegacyApiPolicy](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/internal_lint/lib/src/legacy_api.dart#L19) | rrousselGit/riverpod | 小さな値と判定 |
| 8 | [_FindNestedDependency](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod_lint/lib/src/lints/provider_dependencies.dart#L52) | rrousselGit/riverpod | 継承・委譲 |
| 9 | [IncludeSite](https://github.com/masa-futa/scenario_patrol/blob/f305ffa/packages/scenario_patrol_generator/lib/src/resolver/flows.dart#L55) | masa-futa/scenario_patrol | 小さな値と判定 |
| 10 | [EvalFactory](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod_devtool_core/lib/src/vm_service/eval.dart#L42) | rrousselGit/riverpod | **検討に値する**: 直列化のキューを分けられる |
| 11 | [_Site](https://github.com/rrousselGit/riverpod/blob/eefce89/tools/repo_checks/lib/src/link_check.dart#L323) | rrousselGit/riverpod | コンストラクタ・初期化子 |
| 12 | [CounterModel](https://github.com/flutter/samples/blob/6e54d90/add_to_app/prebuilt_module/flutter_module/lib/main.dart#L27) | flutter/samples | コンストラクタ・初期化子 |
| 13 | [LinkPolicy](https://github.com/rrousselGit/riverpod/blob/eefce89/tools/repo_checks/lib/src/link_check.dart#L18) | rrousselGit/riverpod | 小さな値と判定 |
| 14 | [_FunctionalProviderView](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod/lib/src/core/provider/functional_provider.dart#L103) | rrousselGit/riverpod | 継承・委譲 |
| 15 | [SimpleDatabase](https://github.com/flutter/samples/blob/6e54d90/background_isolate_channels/lib/simple_database.dart#L65) | flutter/samples | 同じ対象の状態 |
| 16 | [CounterModel](https://github.com/flutter/samples/blob/6e54d90/add_to_app/fullscreen/flutter_module_fullscreen/lib/main.dart#L27) | flutter/samples | コンストラクタ・初期化子 |
| 17 | [_Utils](https://github.com/rrousselGit/riverpod/blob/eefce89/tools/dart_mutant/lib/src/remove_widget.dart#L256) | rrousselGit/riverpod | コンストラクタ・初期化子 |
| 18 | [_SliverVariableTreeState](https://github.com/rrousselGit/riverpod/blob/eefce89/packages/riverpod_devtool/lib/src/state_inspector/inspector.dart#L182) | rrousselGit/riverpod | 未使用のフィールド |
| 19 | [CounterModel](https://github.com/flutter/samples/blob/6e54d90/add_to_app/android_view/flutter_module_using_plugin_android_view/lib/main.dart#L39) | flutter/samples | コンストラクタ・初期化子 |
| 20 | [IdCatalog](https://github.com/masa-futa/scenario_patrol/blob/f305ffa/packages/scenario_patrol_generator/lib/src/resolver/id_catalog.dart#L39) | masa-futa/scenario_patrol | **検討に値する**: 読むだけの一覧に、使用の記録が同居 |

</details>
