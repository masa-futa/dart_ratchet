# dart_ratchet

Dart / Flutter のコード品質を数値で測り、**悪化だけ**を CI で止める CLI と GitHub Action です。

> 開発中です。まだ pub.dev と GitHub Marketplace には公開していません。

## CLI

```console
$ dart pub global activate --source git https://github.com/masa-futa/dart_ratchet.git
$ dart_ratchet check       # 測って判定する
$ dart_ratchet baseline    # 今ある違反を許容する
$ dart_ratchet hotspots    # よく変わり、複雑なファイルを表示する
```

## GitHub Action

```yaml
name: 品質チェック
on: pull_request

permissions:
  contents: read
  pull-requests: write

jobs:
  quality:
    runs-on: ubuntu-latest
    # 続けて push したとき、古い結果でコメントを上書きしない。
    concurrency:
      group: quality-${{ github.event.pull_request.number }}
      cancel-in-progress: true
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 2 # 分岐元と比べるため
      - uses: dart-lang/setup-dart@v1
      - run: dart pub get
      - run: dart analyze --format=json > analyze.json || true
      - run: |
          rm -f tests.json
          dart test --file-reporter=json:tests.json || true
      - uses: masa-futa/dart_ratchet@main
        with:
          analyze: analyze.json
          tests: tests.json
```

解析とテストの失敗は、Action がまとめて合否にします。`|| true` を付けるのはそのためです。Flutter では、`setup-dart` の代わりに Flutter を入れる Action を使い、`dart` の `pub get` と `test` を `flutter` に替えてください。

使えるイベントは `pull_request` です。`pull_request_target` では PR の変更を測れないため、失敗にします。

| 入力 | 既定 | 内容 |
| --- | --- | --- |
| `working-directory` | `.` | 計測するパッケージの場所 |
| `analyze` / `tests` / `arch-tests` | なし | 各ツールの出力ファイル。`working-directory` からの相対パス。省くと表に出ない |
| `comment` | `true` | PR に要約を投稿するか |
| `line-comments` | `true` | 失敗の原因の行に、最大10件のコメントを投稿するか |

出力は `passed`(合格なら `true`)と `report`(`check` の JSON の場所)です。Dart 3.13 以上が要ります。

フォークからの PR では GitHub が書き込みの権限を渡さないため、コメントは付きません。合否と、実行結果ページの要約は同じです。

## 文書

- 導入の手順: [docs/getting-started.md](docs/getting-started.md)
- AI エージェント向けの手順: [docs/ai-guide.md](docs/ai-guide.md)
- JSON の形式: [docs/json-schema.md](docs/json-schema.md)
- 仕様: [docs/specification.md](docs/specification.md)
- しきい値の根拠: [docs/calibration.md](docs/calibration.md)
- 進め方とレビューの観点: [CONTRIBUTING.md](CONTRIBUTING.md)
