# 導入の手順

Dart 3.13 以上が要ります。計測するプロジェクトの `pubspec.yaml` は変えません。

## 1. 入れて測る

```console
$ dart pub global activate --source git https://github.com/masa-futa/dart_ratchet.git
$ cd <pubspec.yaml のある場所>
$ dart_ratchet check
```

`lib` と `bin` を測り、しきい値を超えた宣言を表示します。error が1件でもあれば終了コード 1 です。

## 2. 既存の違反を許容する

```console
$ dart_ratchet baseline
$ git add quality_baseline.json
```

記録した値までは許容し、新しい違反と、記録より悪くなったものだけを失敗にします。直して値が下がったら、同じコマンドで書き直してください。許容する値も下がります。

GitHub Action だけで使うなら、この手順は省けます。Action は PR の分岐元と比べます。ローカルでも同じ判定にしたいときに作ってください。

## 3. CI で止める

[README の workflow](../README.md#github-action) を `.github/workflows/quality.yml` に置きます。PR に結果の表が1件付き、push のたびに更新されます。

モノレポでは、パッケージごとに Action を呼び、`working-directory` を指定します。要約のコメントはパッケージごとに分かれます。

GitHub Actions 以外では、`dart_ratchet check` の終了コードで判定できます。

| 終了コード | 意味 |
| --- | --- |
| 0 | 合格 |
| 1 | 違反あり |
| 2 | 設定の誤り、構文エラーなどで判定できない |

## 4. 設定を変える

変えたいところだけを `quality.yaml` に書きます。

```yaml
paths: [lib, bin, tool]
exclude:
  - "lib/l10n/**"
metrics:
  cyclomatic-complexity:
    threshold: 12
  parameter-count: false
  lcom4: true
```

指標の一覧と既定値は[仕様の 2](specification.md#2-指標)、書き方は[仕様の 3](specification.md#3-設定qualityyaml)にあります。

1か所だけ外すときは、理由を付けてコードに書きます。外した件数は毎回表示されます。

```dart
// quality:ignore cyclomatic-complexity -- 状態遷移の表をそのまま写しているため
State next(State state, Event event) {
```

## 5. 直す順番を決める

```console
$ dart_ratchet hotspots --since 2026-01-01
```

よく変わり、複雑なファイルから順に表示します。既存の違反を減らすときは、ここから始めると効果が出やすくなります。Git 2.37 以上が要ります。
