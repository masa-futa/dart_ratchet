#!/usr/bin/env bash
# 分岐元と HEAD を測り、要約を作る。合否は出力の code に書き、このスクリプトは 0 で終わる。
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
  # チェックアウトが分岐先そのものになり、何を変えても合格になる。
  echo '::error title=dart_ratchet::pull_request_target では使えません。pull_request を使ってください。'
  exit 0
fi

# git が作る一時的なチェックアウトの後始末。
trap 'git worktree remove --force "$work/base" >/dev/null 2>&1 || true' EXIT

root=$(cd "$WORKING_DIRECTORY" && pwd -P)
cd "$root"
prefix=$(git rev-parse --show-prefix)

# PR の内容を含む出力から、Actions のコマンドを実行させない。
quietly() {
  local token code=0
  token=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
  echo "::stop-commands::$token"
  "$@" || code=$?
  echo
  echo "::$token::"
  return "$code"
}

fetch_commit() {
  git cat-file -e "$1^{commit}" 2>/dev/null && return
  local depth=()
  # 完全な clone に --depth を付けると、履歴が切れてしまう。
  if [[ $(git rev-parse --is-shallow-repository) == true ]]; then
    depth=(--depth=1)
  fi
  git fetch --quiet --no-tags ${depth[@]+"${depth[@]}"} origin "$1"
}

# 分岐元のコミットを出力する。取得できなければ 1。
base_commit() {
  local parents=() line
  # 浅い clone では rev-list に親が出ないので、コミットの中身を読む。
  while read -r line; do
    parents+=("$line")
  done < <(git cat-file -p HEAD | sed -n '/^$/q; s/^parent //p')
  if [[ ${#parents[@]} -eq 2 && ${parents[1]} == "$PR_HEAD_SHA" ]]; then
    fetch_commit "${parents[0]}" >&2 && echo "${parents[0]}"
  else
    fetch_commit "$PR_BASE_SHA" >&2 && git merge-base HEAD "$PR_BASE_SHA"
  fi
}

# 取得できなければ 1、取得した内容を測れなければ 2。
measure_base() {
  local commit config code=0
  commit=$(base_commit) || return 1
  # LFS の実体は計測に要らない。
  GIT_LFS_SKIP_SMUDGE=1 git worktree add --quiet --detach "$work/base" "$commit" || return 2
  # この PR で足したパッケージでは、分岐元にディレクトリがない。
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
    echo '::warning title=dart_ratchet::分岐元を測れなかったため、「変更前」の値を出しません。'
  else
    # 基準がないまま判定すると、悪化が合格に、既存の違反が不合格になる。
    can_judge=false
    if [[ $base -eq 1 ]]; then
      hint='actions/checkout に fetch-depth: 2 を、PR の先頭をチェックアウトするときは fetch-depth: 0 を指定してください。'
    else
      hint='分岐元の構文エラーなどが原因です。ログを確認し、dart_ratchet baseline で基準を作ってください。'
    fi
    echo "::error title=dart_ratchet::分岐元を測れず、ベースラインもないため判定できません。$hint"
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
    printf '\n<details><summary>全件の詳細</summary>\n\n``````text\n'
    # 1ステップの上限は 1MiB。文字の途中で切れた分は捨てる。
    "$CLI" "${check[@]}" 2>&1 | head -c 900000 | iconv -c -f UTF-8 -t UTF-8 || true
    printf '\n``````\n\n</details>\n'
  fi
} >>"$GITHUB_STEP_SUMMARY"

{
  echo "code=$code"
  [[ $code -ne 0 ]] || echo 'passed=true'
} >>"$GITHUB_OUTPUT"
