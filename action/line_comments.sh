#!/usr/bin/env bash
# 失敗の原因の行にコメントする。同じ指摘には、目印で見つけた前回のコメントを更新する。
# 投稿できなくても合否は変えない。解消した指摘のコメントは、返信が消えないよう残す。
set -euo pipefail

limit=10 # 残りは要約に出ている。
comments=repos/$GITHUB_REPOSITORY/pulls

warn() {
  echo "::warning title=dart_ratchet::$1"
}

[[ -s ${ANNOTATIONS:-} ]] || exit 0
[[ $(jq length "$ANNOTATIONS") -gt 0 ]] || exit 0

cd "$WORKING_DIRECTORY"
prefix=$(git rev-parse --show-prefix)

if ! pages=$(gh api --paginate "$comments/$PR_NUMBER/comments?per_page=100"); then
  warn '行へのコメントを読めませんでした。要約は実行結果のページにあります。'
  exit 0
fi
own=$(jq -cs '[.[][] | select(.user.login == "github-actions[bot]") | {id, body}]' <<<"$pages")

# 測ったのはマージ結果。PR の先頭とファイルが違えば、行番号がずれている。
same_as_head() {
  git diff --quiet "$PR_HEAD_SHA" HEAD -- ":(literal)$1" 2>/dev/null
}

create() {
  jq --arg commit "$PR_HEAD_SHA" '. + {commit_id: $commit}' <<<"$1" |
    gh api --method POST "$comments/$PR_NUMBER/comments" --input - >/dev/null 2>&1
}

post() {
  local item=$1 body marker path line found
  marker=$(jq -r .marker <<<"$item")
  path=$(jq -r .path <<<"$item")
  line=$(jq -r '.line // empty' <<<"$item")
  body=$(jq '{body: (.marker + "\n" + .body)}' <<<"$item")

  found=$(jq -c --arg marker "$marker" \
    'first(.[] | select(.body | startswith($marker + "\n"))) // empty' <<<"$own")
  if [[ -n $found ]]; then
    if ! jq -e --argjson new "$body" '.body == $new.body' <<<"$found" >/dev/null; then
      gh api --method PATCH "$comments/comments/$(jq .id <<<"$found")" \
        --input - >/dev/null 2>&1 <<<"$body"
    fi
    return
  fi

  body=$(jq --arg path "$prefix$path" '. + {path: $path}' <<<"$body")
  if [[ -n $line ]] && same_as_head "$path" &&
    create "$(jq --argjson line "$line" '. + {line: $line, side: "RIGHT"}' <<<"$body")"; then
    return
  fi
  # 関数の中だけを変えた PR では、名前の行が差分になく 422 で断られる。
  create "$(jq '. + {subject_type: "file"}' <<<"$body")"
}

failed=0
while IFS= read -r item; do
  post "$item" || failed=$((failed + 1))
done < <(jq -c --argjson limit "$limit" '.[:$limit][]' "$ANNOTATIONS")
[[ $failed -eq 0 ]] || warn "行へのコメントを${failed}件投稿できませんでした。要約に同じ内容があります。"
