# AI エージェント向けの手順

コードを変えた後に品質を確かめ、悪化を直すための手順です。`AGENTS.md` や `CLAUDE.md` から、この文書へのリンクか下の「貼り付ける文面」を使ってください。

## 手順

1. 変更の前の状態を測る。ベースライン(`quality_baseline.json`)があれば省ける

   ```console
   $ dart_ratchet check --format json --output /tmp/before.json
   ```

2. コードを変える
3. 測る

   ```console
   $ dart_ratchet check --base-report /tmp/before.json --format json --output /tmp/after.json
   ```

4. 終了コードを見る。0 なら終わり。2 なら判定できていないので、標準エラーの原因を直して測り直す
5. 1 なら、直すものを取り出す

   ```console
   $ jq '.findings[] | select(.severity == "error" and .status != "existing")
       | {file, line, symbol, metric, before, value, threshold, details}' /tmp/after.json
   ```

6. 直して 3 に戻る

## 読み方

- `status` が `existing` のものは、前からある違反。頼まれていなければ触らない
- `value` を `threshold` 以下にするか、`baseline` 以下に戻せば合格になる。`threshold` が `null` の指標は、`before` か `baseline` より増えた分を減らす
- `severity` が `warning` のものは合否に影響しない。変更した箇所のものだけ、直すか判断する
- 全項目の意味は [json-schema.md](json-schema.md)

## してはいけないこと

合格にするために次のことをしない。必要だと考えたら、理由を添えて人に確認する。

- `quality.yaml` のしきい値を緩める、指標を無効にする
- `dart_ratchet baseline` で、悪化した値を記録する
- `// quality:ignore` で外す
- 意味のまとまりを無視して、数値のためだけに関数を分ける

## 貼り付ける文面

```markdown
Dart のコードを変えたら、`dart_ratchet check --format json` を実行する。
終了コードが 1 なら、`findings` のうち `severity` が `error` で `status` が `existing` 以外のものを直す。
2 なら判定できていないので、標準エラーの原因を直す。
しきい値の変更、ベースラインの書き直し、`quality:ignore` の追加は、人に確認してから行う。
```
