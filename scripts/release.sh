#!/usr/bin/env bash
# タグ vX.Y.Z と GitHub Release を作る。
# main への push で .github/workflows/release.yml から呼ぶ（GH_TOKEN と GITHUB_SHA が要る）。
#
# 番号は、前のタグ以降のコミットの PR のブランチ名で決める:
#   feat/* のブランチが1つでもある → マイナーを上げる（0.1.0 → 0.2.0）
#   docs/*, dependabot/* のブランチ → 数えない（これだけならリリースしない）
#   それ以外                       → パッチを上げる（0.1.0 → 0.1.1）
# PR は、squash マージの件名の末尾の (#123) から調べる。
# v* のタグがまだ無ければ v0.1.0 にする。
set -euo pipefail

: "${GITHUB_SHA:?GITHUB_SHA is required}"

latest=$(git tag --list "v*" --sort=-version:refname | head -n 1)

if [ -z "$latest" ]; then
  version=0.1.0
else
  # 前のタグ以降のコミットの件名（1行に1件）
  subjects=$(git log --format=%s "${latest}..${GITHUB_SHA}")
  if [ -z "$subjects" ]; then
    echo "No changes since $latest"
    exit 0
  fi
  IFS=. read -r major minor patch <<< "${latest#v}"

  bump=none
  while read -r subject; do
    # 件名の末尾の (#123) だけを PR 番号とみなす
    pr=$(sed -nE 's/.*\(#([0-9]+)\)$/\1/p' <<< "$subject")
    head=""
    if [ -n "$pr" ]; then
      # 失敗したら止める（番号を間違えて出さないため）
      if ! head=$(gh pr view "$pr" --json headRefName --jq .headRefName); then
        echo "Failed to look up PR #$pr" >&2
        exit 1
      fi
    fi
    case "$head" in
      docs/* | dependabot/*)
        echo "  $subject → $head (skip)"
        continue
        ;;
      feat/*)
        bump=minor
        ;;
      *)
        if [ "$bump" = none ]; then
          bump=patch
        fi
        ;;
    esac
    echo "  $subject → ${head:-(no branch)}"
  done <<< "$subjects"

  if [ "$bump" = none ]; then
    echo "Only docs/* or dependabot/* changes since $latest"
    exit 0
  elif [ "$bump" = minor ]; then
    version="${major}.$((minor + 1)).0"
  else
    version="${major}.${minor}.$((patch + 1))"
  fi
fi

new="v${version}"
echo "Creating $new"

# タグは GitHub の API で作る（git push はしない）
notes_args=(--generate-notes)
if [ -n "$latest" ]; then
  notes_args+=(--notes-start-tag "$latest")
fi
gh release create "$new" --target "$GITHUB_SHA" --title "$new" "${notes_args[@]}"
