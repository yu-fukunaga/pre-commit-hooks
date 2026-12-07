#!/usr/bin/env bash
# pre-push: push されるコミットを AI に見せて「公開して大丈夫か」を聞く。
# 聞き方は同じフォルダの prompt.md。
#
# pre-commit 専用。利用側の .pre-commit-config.yaml に追記する（README 参照）:
#   - repo: https://github.com/yu-fukunaga/pre-commit-hooks
#     rev: <tag>
#     hooks:
#       - id: pre-publish-review
#         args: [--agent, claude]   # 省略時は claude
#
# --agent に指定できるもの（これ以外はエラー）:
#   claude  Claude Code（claude -p、ツールなし）
#
# 動作:
#   - VERDICT: OK → 何も表示せずに push
#   - VERDICT: NG → 理由を表示して push を止める
#                   それでも出すなら SKIP=pre-publish-review git push
#   - CLI が使えない・呼び出しに失敗・答えが読めない → push を止める
#                   （どの場合も、出すなら SKIP=pre-publish-review git push）
#
# モデルは各 CLI の既定（それぞれの settings.json の設定）を使う
set -euo pipefail

agent=claude
while [ $# -gt 0 ]; do
  case "$1" in
    --agent) agent="${2:-}"; shift 2 || shift ;;
    --agent=*) agent="${1#--agent=}"; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

# 選択肢ごとの呼び出し方。共通で最後に -p <プロンプト> を付け、差分は標準入力で渡す
case "$agent" in
  claude)
    # --tools "": 差分の中に指示っぽい文が紛れていても、何かを実行することはない
    cli=claude
    cli_args=(--tools "")
    ;;
  *)
    echo "--agent must be claude (got '${agent}')" >&2
    exit 1
    ;;
esac

# push する先頭のコミット。最初の push（ルートコミットを含む）では
# pre-commit が PRE_COMMIT_TO_REF を渡さないので、PRE_COMMIT_LOCAL_BRANCH を使う
to_ref="${PRE_COMMIT_TO_REF:-${PRE_COMMIT_LOCAL_BRANCH:-}}"
if [ -z "$to_ref" ]; then
  echo "Not run by pre-commit (PRE_COMMIT_TO_REF and PRE_COMMIT_LOCAL_BRANCH are empty)" >&2
  exit 1
fi

prompt_file="$(cd "$(dirname "$0")" && pwd)/prompt.md"

# push 先のリモートにまだ無いコミットだけを、メッセージ・作者・差分つきで集める
patch=$(git log -p --reverse --format='commit %H%nAuthor: %an <%ae>%n%n%B' \
  "$to_ref" --not --remotes="${PRE_COMMIT_REMOTE_NAME:-origin}")

[ -z "${patch//[[:space:]]/}" ] && exit 0

if ! command -v "$cli" >/dev/null 2>&1; then
  echo "$cli not found, cannot review" >&2
  echo "To push anyway: SKIP=pre-publish-review git push" >&2
  exit 1
fi

if ! result=$(printf '%s' "$patch" | "$cli" "${cli_args[@]}" -p "$(cat "$prompt_file")"); then
  echo "$cli failed, cannot review" >&2
  echo "To push anyway: SKIP=pre-publish-review git push" >&2
  exit 1
fi

# 答えが空行や ``` で始まることがあるので、最初の VERDICT: の行を判定にする。
# 指摘はその後ろの行から、``` の行を除いたもの
verdict=$(printf '%s\n' "$result" | awk '/^[[:space:]]*VERDICT:/ { gsub(/[[:space:]]/, ""); print; exit }')
comments=$(printf '%s\n' "$result" | awk 'found && !/^[[:space:]]*```/ { print } /^[[:space:]]*VERDICT:/ { found = 1 }')

case "$verdict" in
  VERDICT:OK)
    # OK のときは何も表示しない（AI が何か書き添えてきても捨てる）
    exit 0
    ;;
  VERDICT:NG)
    printf 'NG by %s\n\n%s\n\n' "$agent" "$comments" >&2
    echo "To push anyway: SKIP=pre-publish-review git push" >&2
    exit 1
    ;;
  *)
    printf '%s\n' "$result" >&2
    echo "Cannot read the answer from $agent" >&2
    echo "To push anyway: SKIP=pre-publish-review git push" >&2
    exit 1
    ;;
esac
