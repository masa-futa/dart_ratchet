#!/usr/bin/env bash
# Measures the base commit and HEAD, and writes the summary. The result goes to the output "code", and this script exits
# with 0.
set -euo pipefail
# shellcheck source=action/common.sh
source "$(dirname "$0")/common.sh"

work=$(mktemp -d "$RUNNER_TEMP/dart_ratchet.XXXXXX")
summary=$work/summary.md
report=$work/report.json
{
  echo 'passed=false'
  echo 'code=2'
  echo "summary=$summary"
  echo "report=$report"
  echo "annotations=$work/annotations.json"
} >>"$GITHUB_OUTPUT"

if [[ $GITHUB_EVENT_NAME == pull_request_target ]]; then
  # The checkout would be the target branch itself, so any change would pass.
  echo '::error title=dart_ratchet::pull_request_target is not supported. Use pull_request instead.'
  exit 0
fi

# Clean up the temporary checkout made by git.
trap 'git worktree remove --force "$work/base" >/dev/null 2>&1 || true' EXIT

root=$(cd "$WORKING_DIRECTORY" && pwd -P)
cd "$root"
prefix=$(git rev-parse --show-prefix)

# Keeps output that contains text from the PR from running Actions commands.
quietly() {
  local token code=0
  token=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
  echo "::stop-commands::$token"
  "$@" || code=$?
  echo
  echo "::$token::"
  return "$code"
}

# Prints the base commit. Returns 1 if it cannot be fetched.
base_commit() {
  local parents=() line
  # In a shallow clone rev-list does not show the parents, so read the commit object.
  while read -r line; do
    parents+=("$line")
  done < <(git cat-file -p HEAD | sed -n '/^$/q; s/^parent //p')
  if [[ ${#parents[@]} -eq 2 && ${parents[1]} == "$PR_HEAD_SHA" ]]; then
    fetch_commit "${parents[0]}" >&2 && echo "${parents[0]}"
  else
    fetch_commit "$PR_BASE_SHA" >&2 && git merge-base HEAD "$PR_BASE_SHA"
  fi
}

# Returns 1 if the base commit cannot be fetched, 2 if it was fetched but cannot be measured.
measure_base() {
  local commit config code=0
  commit=$(base_commit) || return 1
  # Measuring does not need the LFS files themselves.
  GIT_LFS_SKIP_SMUDGE=1 git worktree add --quiet --detach "$work/base" "$commit" || return 2
  # If this PR adds the package, the directory does not exist at the base commit.
  mkdir -p "$work/base/$prefix"
  config=$root/quality.yaml
  if [[ ! -f $config ]]; then
    config=$work/quality.yaml
    : >"$config"
  fi
  "$CLI" check --root "$work/base/$prefix" --config "$config" \
    --no-baseline --allow-empty --format json --output "$work/base.json" || code=$?
  [[ $code -le 1 ]] || return 2
}

check=(check --root "$root")
can_judge=true
if [[ -n $PR_BASE_SHA ]]; then
  base=0
  quietly measure_base || base=$?
  if [[ $base -eq 0 ]]; then
    check+=(--base-report "$work/base.json")
  elif [[ -f $root/quality_baseline.json ]]; then
    echo '::warning title=dart_ratchet::Could not measure the base commit, so the "Before" values are left out, and circular-dependency is not judged if it is on.'
  else
    # Without a reference, regressions would pass and existing violations would fail.
    can_judge=false
    if [[ $base -eq 1 ]]; then
      hint='Set fetch-depth: 2 on actions/checkout, or fetch-depth: 0 if you check out the PR head.'
    else
      hint='The base commit may have a syntax error, for example. Check the log, and create a baseline with dart_ratchet baseline.'
    fi
    echo "::error title=dart_ratchet::Could not measure the base commit and there is no baseline, so there is nothing to compare with. $hint"
  fi
fi

if [[ $can_judge == true ]]; then
  code=0
  quietly "$CLI" "${check[@]}" --format json --output "$report" || code=$?
  [[ $code -le 1 ]] || rm -f "$report"
fi

render=(report --input "$report" --root "$root" --id "$(summary_id "$WORKING_DIRECTORY")" --output "$summary" --annotations "$work/annotations.json")
for pair in "analyze:$ANALYZE" "tests:$TESTS" "arch-tests:$ARCH_TESTS"; do
  file=${pair#*:}
  [[ -z $file ]] || render+=("--${pair%%:*}" "$root/$file")
done
code=0
quietly "$CLI" "${render[@]}" || code=$?

{
  cat "$summary"
  if [[ -f $report ]]; then
    printf '\n<details><summary>Full details</summary>\n\n``````text\n'
    # A step summary is limited to 1 MiB. Drop a character that is cut in half.
    "$CLI" "${check[@]}" 2>&1 | head -c 900000 | iconv -c -f UTF-8 -t UTF-8 || true
    printf '\n``````\n\n</details>\n'
  fi
} >>"$GITHUB_STEP_SUMMARY"

{
  echo "code=$code"
  [[ $code -ne 0 ]] || echo 'passed=true'
} >>"$GITHUB_OUTPUT"
