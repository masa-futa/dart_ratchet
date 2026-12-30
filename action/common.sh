# shellcheck shell=bash

# The package directory, used in the summary marker. Empty for the top of the repository.
#
# Derived from the input string alone, so that it stays the same even if the PR deletes the directory.
summary_id() {
  local part id=''
  local path=${1#"${GITHUB_WORKSPACE:-}"}
  while IFS= read -r part; do
    [[ -z $part || $part == . ]] || id+=${id:+/}$part
  done < <(tr '/' '\n' <<<"$path")
  echo "$id"
}

# Fetches the commit unless we already have it.
fetch_commit() {
  git cat-file -e "$1^{commit}" 2>/dev/null && return
  local depth=()
  # In a full clone, --depth would cut off the history.
  if [[ $(git rev-parse --is-shallow-repository) == true ]]; then
    depth=(--depth=1)
  fi
  git fetch --quiet --no-tags ${depth[@]+"${depth[@]}"} origin "$1"
}
