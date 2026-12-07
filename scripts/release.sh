#!/usr/bin/env bash
# フックのファイルが変わっていたら、minor を上げたタグと GitHub Release を作る。release.yml から呼ぶ
set -euo pipefail

: "${GITHUB_SHA:?GITHUB_SHA is required}"

# ここだけの変更ではリリースしない
not_delivered=(
  README.md
  LICENSE
  .gitignore
  .pre-commit-config.yaml
  .github/
  scripts/
)

is_delivered() {
  local file=$1 path
  for path in "${not_delivered[@]}"; do
    case "$path" in
      */) [[ "$file" == "$path"* ]] && return 1 ;;
      *) [ "$file" = "$path" ] && return 1 ;;
    esac
  done
  return 0
}

latest=$(git tag --list "v*" --sort=-version:refname | head -n 1)

if [ -z "$latest" ]; then
  version=0.1.0
else
  # ...: 古いコミットで再実行したときは空になる
  changed=$(git diff --name-only "$latest...$GITHUB_SHA")
  delivered=""
  while read -r file; do
    [ -z "$file" ] && continue
    if is_delivered "$file"; then
      delivered+="$file"$'\n'
    fi
  done <<< "$changed"

  if [ -z "$delivered" ]; then
    echo "No changes to the hooks since $latest"
    exit 0
  fi
  printf 'Changed hook files since %s:\n%s' "$latest" "$delivered"

  IFS=. read -r major minor _ <<< "${latest#v}"
  version="${major}.$((minor + 1)).0"
fi

new="v${version}"
echo "Creating $new"

notes_args=(--generate-notes)
if [ -n "$latest" ]; then
  notes_args+=(--notes-start-tag "$latest")
fi
gh release create "$new" --target "$GITHUB_SHA" --title "$new" "${notes_args[@]}"
