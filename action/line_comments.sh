#!/usr/bin/env bash
# Comments on the lines that caused the failure. For a finding that already has a comment, finds it by its marker and
# updates it.
# The result stays the same even if posting fails. Comments on resolved findings stay, so that replies are not lost.
set -euo pipefail
# shellcheck source=action/common.sh
source "$(dirname "$0")/common.sh"

limit=10 # The summary lists the rest.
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
  warn 'Could not read the line comments. The summary is on the workflow run page.'
  exit 0
fi
own=$(jq -cs '[.[][] | select(.user.login == "github-actions[bot]") | {id, body}]' <<<"$pages")
# Files outside the diff cannot be commented on, so do not let them use up the limit.
targets=$(jq -c --argjson limit "$limit" --arg prefix "$prefix" \
  --slurpfile files <(jq -c '.[].filename' <<<"$files") '
  [.[] | select(($prefix + .path) as $path | $files | index($path))] | .[:$limit][]
' "$ANNOTATIONS")
[[ -n $targets ]] || exit 0

fetch_commit "$PR_HEAD_SHA" || true

# We measured the merge result. If the file differs from the PR head, the line numbers are off.
same_as_head() {
  git diff --quiet "$PR_HEAD_SHA" HEAD -- ":(literal)$1" 2>/dev/null
}

# HTTP status of the rejection.
status=''

# Returns 1 if the request fails, with the reason in status.
request() {
  local errors
  # Writing in quick succession triggers GitHub's secondary rate limit.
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
    # If the PR only changes the inside of a function, the line with its name is not in the diff and GitHub returns 422.
    [[ $status == 422 ]] || return 1
  fi
  create "$(jq '. + {subject_type: "file"}' <<<"$body")"
}

while IFS= read -r item; do
  status=''
  if ! post "$item"; then
    warn "Could not post a line comment (HTTP ${status:-unknown}). The summary has the same information."
    # If the cause is a permission or a rate limit, the rest would be rejected too.
    [[ $status == 422 ]] || break
  fi
done <<<"$targets"
