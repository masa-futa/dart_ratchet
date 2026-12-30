<!-- dart_ratchet:summary -->
## ❌ 品質チェック: 1件の修正が必要です

| チェック | 結果 | 詳細 |
| --- | --- | --- |
| dart analyze | ❌ | エラー2件、警告3件 |
| テスト | ❌ | 4件失敗、3件成功、1件スキップ |
| 依存ルール | ✅ | 違反なし |
| 品質指標 | ❌ | 悪化1件、警告1件 |

### 修正が必要

| 場所 | 指標 | 変更前 → 変更後 | 上限 |
| --- | --- | --- | --- |
| `lib/cart_notifier.dart:42` `CartNotifier.applyCoupon` | 循環的複雑度 | 12 → 18 | 15 |

### 確認をおすすめ

- `lib/order_repository.dart`: `!` の数が2増えました(1 → 3)

### dart analyze の指摘

- エラー `lib/a.dart:2` `return_of_invalid_type`: `A value of type 'String' can't be returned from the function 'f' because it has a return type of 'int'.`
- エラー `test/broken_test.dart:1` `invalid_assignment`: `A value of type 'String' can't be assigned to a variable of type 'int'.`
- 警告 `lib/a.dart:1` `unused_import`: `Unused import: 'dart:io'.`
- 警告 `lib/a.dart:4` `dead_code`: `Dead code.`
- 警告 `test/broken_test.dart:1` `unused_local_variable`: `The value of the local variable 'x' isn't used.`

### 失敗したテスト

- `test/a_test.dart:7` `` fails | `x` ``: `Expected: <2> Actual: <1>`
- `test/a_test.dart:8` `throws`: `Bad state: x`
- `test/a_test.dart:11` `late`: `late`
- `test/broken_test.dart` `loading test/broken_test.dart`: `Failed to load "test/broken_test.dart": test/broken_test.dart:1:23: Error: A value of type 'String' can't be assigned to a variable of type 'int'. void main() { int x = "a"; } ^`

無効な指標: `lcom4` / 除外コメント: 1件
