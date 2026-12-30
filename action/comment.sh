#!/usr/bin/env bash
# Posts a single summary comment and updates it from then on. The result stays the same even if posting fails.
set -euo pipefail
# shellcheck source=action/common.sh
source "$(dirname "$0")/common.sh"

if [[ ! -s ${SUMMARY:-} ]]; then
  SUMMARY=$(mktemp)
  id=$(summary_id "$WORKING_DIRECTORY")
  printf '<!-- dart_ratchet:summary%s -->\n## ❌ Quality check: failed to run\n\nSee the Actions log for details.\n' \
    "${id:+ $id}" >"$SUMMARY"
fi

comments=repos/$GITHUB_REPOSITORY/issues
marker=$(head -n 1 "$SUMMARY")

# Keep the body out of the arguments, to avoid the length limit and the expansion of values that start with `@`.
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
  echo '::warning title=dart_ratchet::Could not comment on the PR. PRs from forks do not have permission. The summary is on the workflow run page.'
fi
