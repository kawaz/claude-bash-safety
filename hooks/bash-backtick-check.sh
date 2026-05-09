#!/bin/bash
# PreToolUse hook for the Bash tool.
#
# Catches the case where a Bash command argument contains a backtick `` ` ``
# inside a double-quoted string `"..."`. zsh/bash parse this as a
# command substitution and *execute* whatever is between the backticks,
# silently dropping the output (or running an arbitrary command if the
# token happens to be a real binary).
#
# This is the same class of bug as Markdown-style inline code being
# pasted into a shell argument: e.g. `cmux-msg reply X "DR-0004 で `get`
# を ..."` runs `get` as a command and replaces the substitution with
# its (empty) stdout.
#
# Detection is intentionally fuzzy. We only check for the pattern
# `"[^"]*\`` (a double quote that opens a span containing a backtick
# before the next double quote). False positives are rare and harmless;
# false negatives are the failure mode we want to avoid.
# NOTE: deliberately not using `set -e`. If the hook itself fails (jq missing,
# malformed input, etc.) we should fall through with exit 0 rather than block
# the user's tool call.

input=$(cat)
command=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
[ -n "$command" ] || exit 0

if printf '%s' "$command" | grep -qE '"[^"]*`'; then
    cat >&2 <<'EOF'
Bash command 引数の double quote `"..."` 内に backtick `` ` `` が含まれています。
zsh/bash は double quote 内の backtick を **command substitution** として実行してしまいます (e.g. `"foo `get` bar"` は `get` を実行してその出力で置換)。

回避策:
  - リテラルとして書きたいなら **single quote** `'...'` を使う
  - 実コマンド埋め込みなら **`$(cmd)`** を使う (backtick より明確、ネスト可、推奨)

例:
  bad:  echo "DR-0004 で `get` を…"        # `get` がコマンド実行される
  good: echo 'DR-0004 で `get` を…'        # literal の backtick
  good: echo "version: $(cat VERSION)"     # 埋め込みは $()

長文や複数の特殊文字を含む場合は heredoc も推奨:
  cmd "$(cat <<'END'
  自由に backtick / $var / \" を書ける本文
  END
  )"
EOF
    exit 2
fi

exit 0
