#!/usr/bin/env bash
# 失敗の原因の行にコメントする。同じ指摘には、目印で見つけた前回のコメントを更新する。
# 投稿できなくても合否は変えない。解消した指摘のコメントは、返信が消えないよう残す。
set -euo pipefail
# shellcheck source=action/common.sh
source "$(dirname "$0")/common.sh"

limit=10 # 残りは要約に出ている。
comments=repos/$GITHUB_REPOSITORY/pulls

warn() {
  echo "::warning title=dart_ratchet::$1"
}

[[ -s ${ANNOTATIONS:-} ]] || exit 0
[[ $(jq length "$ANNOTATIONS") -gt 0 ]] || exit 0

cd "$WORKING_DIRECTORY"
prefix=$(git rev-parse --show-prefix)

fetch_api() {
  gh api --paginate "$comments/$PR_NUMBER/$1?per_page=100"
}

if ! pages=$(fetch_api comments) || ! files=$(fetch_api files); then
  warn '行へのコメントを読めませんでした。要約は実行結果のページにあります。'
  exit 0
fi
own=$(jq -cs '[.[][] | select(.user.login == "github-actions[bot]") | {id, body}]' <<<"$pages")
# 差分にないファイルには投稿できないので、件数の枠を使わせない。
targets=$(jq -c --argjson limit "$limit" --arg prefix "$prefix" \
  --slurpfile files <(jq -c '.[].filename' <<<"$files") '
  [.[] | select(($prefix + .path) as $path | $files | index($path))] | .[:$limit][]
' "$ANNOTATIONS")
[[ -n $targets ]] || exit 0

fetch_commit "$PR_HEAD_SHA" || true

# 測ったのはマージ結果。PR の先頭とファイルが違えば、行番号がずれている。
same_as_head() {
  git diff --quiet "$PR_HEAD_SHA" HEAD -- ":(literal)$1" 2>/dev/null
}

# 断られたときの HTTP のステータス。
status=''

# 作れなければ 1。理由は status に入れる。
request() {
  local errors
  # 続けて書き込むと、GitHub の二次制限にかかる。
  sleep "${WRITE_INTERVAL:-1}"
  if errors=$(gh api --method "$1" "$2" --input - 2>&1 >/dev/null); then
    return
  fi
  status=$(sed -n 's/.*(HTTP \([0-9]*\)).*/\1/p' <<<"$errors" | head -n 1)
  return 1
}

create() {
  request POST "$comments/$PR_NUMBER/comments" \
    < <(jq --arg commit "$PR_HEAD_SHA" '. + {commit_id: $commit}' <<<"$1")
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
      request PATCH "$comments/comments/$(jq .id <<<"$found")" <<<"$body" || return 1
    fi
    return 0
  fi

  body=$(jq --arg path "$prefix$path" '. + {path: $path}' <<<"$body")
  if [[ -n $line ]] && same_as_head "$path"; then
    create "$(jq --argjson line "$line" '. + {line: $line, side: "RIGHT"}' <<<"$body")" && return
    # 関数の中だけを変えた PR では、名前の行が差分になく 422 で断られる。
    [[ $status == 422 ]] || return 1
  fi
  create "$(jq '. + {subject_type: "file"}' <<<"$body")"
}

while IFS= read -r item; do
  status=''
  if ! post "$item"; then
    warn "行へのコメントを投稿できませんでした(HTTP ${status:-不明})。要約に同じ内容があります。"
    # 権限や回数の制限なら、残りも断られる。
    [[ $status == 422 ]] || break
  fi
done <<<"$targets"
