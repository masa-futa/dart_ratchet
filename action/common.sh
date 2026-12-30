# shellcheck shell=bash

# 要約の目印に使う、パッケージの場所。リポジトリの直下なら空。
#
# PR でディレクトリが消えても同じ値になるよう、入力の文字列だけから決める。
summary_id() {
  local part id=''
  local path=${1#"${GITHUB_WORKSPACE:-}"}
  while IFS= read -r part; do
    [[ -z $part || $part == . ]] || id+=${id:+/}$part
  done < <(tr '/' '\n' <<<"$path")
  echo "$id"
}
