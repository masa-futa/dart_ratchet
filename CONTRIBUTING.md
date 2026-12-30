# 進め方

1つの issue を、次の順で進めます。

1. **実装計画** — issue のコメントに、変えるファイル・振る舞い・テストを書く
2. **計画のレビュー** — 計画を書いた担当とは別の AI sub agent が見る
3. **実装** — テストを含める
4. **PR** — `Closes #番号` を付け、確かめたことを書く
5. **PR のレビュー** — 実装した担当とは別の AI sub agent が見る
6. **マージ** — 指摘の解消と CI の成功を条件に squash merge する

## レビューの観点

- **要件**: [仕様](docs/specification.md) と issue の完了条件を満たすか。仕様にない動きを足していないか
- **品質**: 間違った判定、落ちる入力、足りないテストがないか。期待値は実装の出力を写さず、手で計算しているか
- **制約**: 仕様の「制約」を守るか。出力が決定的か。権限が最小か
- **公式の記述**: 次の公式文書に沿うか

指摘は `must`(直すまでマージしない)と `should`(直すか、理由を書く)に分け、根拠を `ファイル:行` で示します。

## 前提にする公式文書

- [Package layout](https://dart.dev/tools/pub/package-layout) / [pubspec](https://dart.dev/tools/pub/pubspec) / [pub global](https://dart.dev/tools/pub/cmd/pub-global)
- [Effective Dart](https://dart.dev/effective-dart)
- [analyzer の変更履歴](https://pub.dev/packages/analyzer/changelog)
- [test の JSON reporter](https://github.com/dart-lang/test/blob/master/pkgs/test/doc/json_reporter.md)
- [Action のメタデータ](https://docs.github.com/en/actions/reference/workflows-and-actions/metadata-syntax)
- [Actions の安全な使い方](https://docs.github.com/en/actions/reference/security/secure-use)
- [Workflow commands](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands)

## 手元での確認

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
```
