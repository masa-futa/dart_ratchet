#!/usr/bin/env bash
# 要約のコメントを1件だけ投稿し、次からは更新する。投稿できなくても合否は変えない。
set -euo pipefail
# shellcheck source=action/common.sh
source "$(dirname "$0")/common.sh"

if [[ ! -s ${SUMMARY:-} ]]; then
  SUMMARY=$(mktemp)
  id=$(summary_id "$WORKING_DIRECTORY")
  printf '<!-- dart_ratchet:summary%s -->\n## ❌ 品質チェック: 実行に失敗しました\n\nActions のログを確認してください。\n' \
    "${id:+ $id}" >"$SUMMARY"
fi

comments=repos/$GITHUB_REPOSITORY/issues
marker=$(head -n 1 "$SUMMARY")

# 本文は引数に載せない。長さの制限と、`@` で始まる値の展開を避ける。
send() {
  jq -n --rawfile body "$SUMMARY" '{body: $body}' |
    gh api --method "$1" "$2" --input - >/dev/null
}

post() {
  local pages id
  pages=$(gh api --paginate "$comments/$PR_NUMBER/comments?per_page=100") || return 1
  id=$(jq -rs --arg marker "$marker" '
    [.[][] | select(.user.login == "github-actions[bot]" and (.body | startswith($marker)))]
    | first | .id // empty' <<<"$pages") || return 1
  if [[ -n $id ]]; then
    send PATCH "$comments/comments/$id"
  else
    send POST "$comments/$PR_NUMBER/comments"
  fi
}

if ! post; then
  echo '::warning title=dart_ratchet::PR にコメントできませんでした。フォークからの PR では権限がありません。要約は実行結果のページにあります。'
fi
