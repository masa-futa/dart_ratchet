# 仕様

この文書が要件の正本です。変えるときは PR で変えます。

## 1. 目的

- ローカル、CI、AI エージェントのどこから実行しても同じ判定になる
- 既存の違反は許容し、新しい悪化だけを失敗にできる
- プロジェクトごとに、指標の無効化としきい値の変更ができる
- PR を開いた人が、何を直せばよいかをコメントだけで判断できる

**やらないこと**: エディタ上の警告、外部からの指標の追加、Swift / Kotlin、重複コード、不要コード、ミューテーションテスト、AI によるレビュー文の生成。

## 2. 指標

しきい値は「この値を超えたら違反」です。

| id | 観点 | 単位 | しきい値 | severity |
| --- | --- | --- | --- | --- |
| `cyclomatic-complexity` | 複雑さ | 関数 | 15 | error |
| `max-nesting` | 複雑さ | 関数 | 4 | error |
| `function-lines` | 大きさ | 関数 | 50 | warning |
| `parameter-count` | 大きさ | 関数 | 5 | warning |
| `lcom4` | 凝集度 | クラス | 1 | warning |
| `null-assertion` | 型・null 安全性 | ファイル | 前回より増加 | warning |
| `type-cast` | 型・null 安全性 | ファイル | 前回より増加 | warning |
| `explicit-dynamic` | 型・null 安全性 | ファイル | 前回より増加 | warning |

変更頻度(変更回数 × 循環的複雑度)は判定に使わず、`hotspots` コマンドで上位を表示します。

### 2.1 関数の単位

- トップレベル関数、メソッド、getter、setter、演算子、コンストラクタを1単位とする
- primary constructor は、宣言と本体(`this { }`)で1単位とする
- 抽象と external の宣言は引数の数だけを測る
- ローカル関数とクロージャは、それを含む単位に合算する
- 関数式を含むトップレベル変数とフィールドの初期化子も、変数名で1単位とする(Riverpod の provider など)。引数の数は測らない。`final a = …, b = …;` のようにまとめた宣言は、名前から後ろだけを測る

### 2.2 数え方

- **循環的複雑度**: 1 に次の数を足す。`if`(collection if を含む)、`for`(collection for を含む)、`while`、`do`、`catch`(`on` だけの節を含む)、`default` と型も `when` もない `_` 以外の `case`(switch 式を含む)、`?:`、`&&`、`||`、`??`、`??=`。`?.`、`when`、パターンの `||` と `&&` は数えない(`when` の条件の中の `&&` などは数える)。同じ本体を共有する連続した `case` も1つずつ数える
- **ネストの深さ**: `if`、`for`、`while`、`do`、`switch`、`try` の入れ子の最大。collection if / for と switch 式も数える。`else if` は深くしない(collection でも同じ)。クロージャは深くしないが、外側の深さは引き継ぐ
- **関数の行数**: 宣言のうちトークンのある行の数。空行、コメントだけの行、ドキュメントコメント、アノテーションは数えない。複数行の文字列は占める行をすべて数える
- **引数の数**: 位置引数と名前付き引数の合計
- **`!`**: 後置の `!` と null-assert パターン。**`as`**: 式と cast パターン(import の `as` は除く)。**`dynamic`**: 明示的に書いた型
- 複雑度とネストでは、アノテーションの中を数えない

### 2.3 LCOM4

同じフィールドを使うメソッドと、互いに呼び合うメソッドをつなぎ、分かれた塊の数を数えます。

- class と mixin が対象。コンストラクタ、static メソッド、抽象メソッドは数えない
- フィールドは、static でないものと、primary constructor の `final` か `var` の付いた引数
- `x` と `this.x` の形だけを自分のメンバーの使用とみなす。引数やローカル変数に隠れた `x`、`other.x`、`super.x` は含めない。`this[i]` や `this + a` のような演算子の呼び出しも、呼び合いとみなさない
- 名前が同じ getter と setter、フィールドとその setter は1つとみなす
- `StatelessWidget` の継承、データクラス、フィールドのないクラス、生成コードは対象外
- データクラス: インスタンスメソッドが `==`、`hashCode`、`toString`、`copyWith`、`toJson`、`props` だけのクラス。これらはほかのクラスでも数えない
- 構文解析だけでは継承元のフィールドが見えない。`shared-fields` に書いた名前(`state` など)はフィールドとして扱う

## 3. 設定(`quality.yaml`)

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

- 隠しディレクトリ、`pubspec.yaml` と同じ階層の `build`、ディレクトリの中のリンクは読まない。計測するファイルが1つもなければ終了コード 2
- ファイルがなければ `recommended` を使う。`exclude` はプリセットに追加し、`paths` と指標ごとの設定は書いた値で置き換える。`exclude` はルートからの相対パスに対する glob で、ディレクトリは `lib/x/**` と書く
- `paths` を省くと、ある方の `lib` と `bin` を測る。`check` にパスを渡せば、そちらを優先する
- 指標には `true`、`false`、または設定を書く
- 知らないキー、知らない指標、型の違いは設定エラー(終了コード 2)
- 一時的な切り替えは `--only` と `--disable`。同時には使えない。`--only` は設定で無効にした指標も有効にする
- コード内の除外は `// quality:ignore lcom4 -- 理由`。行の後ろに書けばその行に、単独の行に書けば次のコードの行に効く。宣言単位の指標は、アノテーションから名前までの行のどれかが対象なら外す。複数はカンマで区切る。ファイル単位の指標では、その行の出現だけを数えない。理由がない、知らない指標、`quality: ignore` や `/* */` などの書き損じはエラー(終了コード 2)

## 4. 判定

- 違反 = 値がしきい値を超えるもの。`null-assertion` などは基準より増えたもの
- 照合のキーは行番号を使わず、指標・ファイル・宣言の名前。ファイルはルートからの相対パス
- ルートは `--root`、`quality.yaml` かベースラインのある最も近い祖先、実行した場所の順で決める
- 基準は、ベースラインのファイルがあればそれ、なければ `--base-report`。どちらもなければ、しきい値だけで判定する
- 状態は次のとおり。`existing` は失敗にしない(b は基準値、v は今回の値)
  - しきい値を持つ指標(v がしきい値を超えたときだけ): b がないか、しきい値以下なら `new`。v > b なら `worsened`。それ以外は `existing`
  - 増加を見る指標: 基準がなければ判定しない。b がなければ 0 とみなし、v > b のとき、b が 0 なら `new`、それ以外は `worsened`
  - 基準を作ったときに無効だった指標は「基準がない」とみなす
- `--base-report` は、ベースラインがあるときは「変更前」の表示だけに使い、合否を変えない
- severity が error の `new` か `worsened` が1件でもあれば不合格
- 終了コードは、0 が合格、1 が違反あり、2 が設定や実行のエラー

## 5. 出力

- 人が読むテキストと、CI や AI が読む JSON(`schemaVersion` 付き)
- 無効化した指標と除外件数を毎回表示する
- 形式は [json-schema.md](json-schema.md)
- 同じ入力なら1バイトも変わらない。時刻や絶対パスを含めない

## 6. GitHub Action

- CLI を呼ぶだけの薄いラッパー。文面は CLI の `report` が作り、Action は投稿だけを担当する
- 要約コメントは PR に1件。目印を埋め込み、push のたびに更新する
- 差分の行へのコメントは、失敗の原因になった箇所だけで最大10件
- 全件の詳細は Actions の実行結果ページに出す
- 分岐元のコミットも計測し「変更前 → 変更後」を出す
- `dart analyze`、テスト、依存ルールの結果を1つの表にまとめる
- 権限は `contents: read` と `pull-requests: write` だけ
- フォークからの PR などで投稿できないときは、失敗にせず実行結果ページに同じ要約を出す

## 7. 制約

- `analyzer` を使うのは `lib/src/analysis/` だけ
- 対象アプリの `dev_dependencies` には入れず `dart pub global activate` で入れる
- `dart_arch_test` 0.3系は `analyzer` 12 未満を必要とするため、この CLI の依存には入れない。使う側のテストか、別のパッケージで実行する
- Dart 3.13 以上
