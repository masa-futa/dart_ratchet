# JSON の形式(schemaVersion 1)

`dart_ratchet check --format json` の出力です。項目を足すだけなら `schemaVersion` は変えません。消すか意味を変えるときに上げます。知らない `schemaVersion` は終了コード 2 になります。

見本: [test/fixtures/report.json](../test/fixtures/report.json)

| 項目 | 内容 |
| --- | --- |
| `tool` | CLI の名前とバージョン |
| `summary.passed` | 合否 |
| `summary.errors` / `warnings` | `new` と `worsened` の件数。`existing` は含めない |
| `summary.existing` | 許容した既存の違反の件数 |
| `summary.improved` | 基準より良くなった件数。1以上なら `dart_ratchet baseline` で基準を更新できる |
| `summary.files` / `excludedFiles` | 計測したファイル数 / `exclude` と生成コードの判定で外した数 |
| `summary.suppressed` | 除外コメントで外した件数 |
| `metrics[]` | 全指標。無効な指標も `enabled: false` で載せる。登録順 |
| `suppressions[]` | 除外コメントの一覧(file、line、metrics、reason) |
| `findings[]` | 違反(下の表) |
| `measurements[]` | 全計測値 |

`findings[]` と `measurements[]` は、file、line、symbol、metric の順に並びます。文字列はコードユニットの順で比べます。

| 項目 | 内容 | findings | measurements |
| --- | --- | --- | --- |
| `metric` / `file` / `symbol` | 照合キー。ファイル単位の指標の `symbol` は空 | ○ | ○ |
| `line` | 宣言の名前の行。ファイル単位の指標は最初の出現 | ○ | ○ |
| `value` | 今回の値 | ○ | ○ |
| `before` | 分岐元の値。分からなければ `null` | ○ | ○ |
| `occurrences` | ファイル単位の指標の出現行 | ○ | ○ |
| `details` | 値の理由(LCOM4 の塊ごとのメンバー名など) | ○ | ○ |
| `threshold` | しきい値。増加を見る指標は `null` | ○ | |
| `baseline` | 判定に使った基準値。なければ `null` | ○ | |
| `severity` | `error` か `warning` | ○ | |
| `status` | `new`、`worsened`、`existing` | ○ | |

## symbol

`f` / `C.m` / `C.m=`(setter)/ `C.unary-` / `C.new`・`C.named`(コンストラクタ)/ `extension on T.m`・`extension<T> on List<T>.m`(無名の extension)。それでも重なるときは、出現順に `#2` を付けます。重なるのは、型引数まで同じ無名の extension に同じ名前のメンバーがあるときだけです。このときは、片方を消すと別の宣言と照合されることがあります。extension に名前を付けると避けられます。

## hotspots(schemaVersion 1)

`dart_ratchet hotspots --format json` の出力です。`schemaVersion` は `check` とは別に数えます。

| 項目 | 内容 |
| --- | --- |
| `tool` | CLI の名前とバージョン |
| `files` / `excludedFiles` | 計測したファイル数 / `exclude` で外した数 |
| `shallow` | 浅い clone で、履歴の一部しか見ていなければ `true` |
| `since` | `--since` の日付。なければ `null` |
| `hotspots[]` | 得点の高い順。同点はパスの順。`--top` の件数まで |
| `hotspots[].file` | ルートからの相対パス |
| `hotspots[].changes` | 変更回数 |
| `hotspots[].complexity` | ファイル内の循環的複雑度の合計 |
| `hotspots[].score` | `changes` × `complexity` |
