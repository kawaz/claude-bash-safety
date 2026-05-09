#!/usr/bin/env bash
# claude-bash-safety の bash-backtick-check.sh をドライランで検証。
# JSON で食わせ、exit code を確認する (block / pass / edge / fail-open)。
#
# テスト入力は single quote 内に backtick / $() を **リテラルとして** 渡すのが
# 目的なので、展開抑止 (SC2016) は意図的。file-level で無効化する。
# shellcheck disable=SC2016

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
HOOK="$REPO_ROOT/hooks/bash-backtick-check.sh"
export CLAUDE_PLUGIN_ROOT="$REPO_ROOT"

[ -x "$HOOK" ] || { echo "FAIL: $HOOK not found or not executable" >&2; exit 1; }

fail=0

# usage: assert_case <label> <expected_exit> <json_input>
assert_case() {
  local label="$1"; shift
  local expected="$1"; shift
  local input="$1"; shift
  local actual
  actual=$(printf '%s' "$input" | "$HOOK" >/dev/null 2>&1; echo $?)
  actual=$(echo "$actual" | tail -1)
  if [ "$actual" = "$expected" ]; then
    printf 'PASS  %-55s (exit=%s)\n' "$label" "$actual"
  else
    printf 'FAIL  %-55s expected=%s actual=%s\n' "$label" "$expected" "$actual" >&2
    fail=$((fail+1))
  fi
}

# jq でエスケープを確実にするため、command 文字列は --arg で JSON 化する。
mk() { jq -cn --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c}}'; }

# ---- block (exit=2): double quote 内に backtick ----
assert_case "backtick inside double quote"        2 "$(mk 'echo "result: `x`"')"
assert_case "markdown-style inline code in dquote" 2 "$(mk 'cmux reply "DR-0004 で `get` を明示"')"
assert_case "backtick then unmatched quote"       2 "$(mk 'echo "foo `bar')"
assert_case "dquote span with backtick mid-cmd"   2 "$(mk 'true && echo "a `b` c"')"

# ---- pass (exit=0) ----
assert_case "single quote with backtick (literal)" 0 "$(mk "echo 'literal \`get\` here'")"
assert_case "no backtick at all"                   0 "$(mk 'echo "plain double quoted"')"
assert_case "command substitution \$()"            0 "$(mk 'echo "version: $(cat VERSION)"')"
assert_case "backtick outside any quote"           0 "$(mk 'echo hello `date`')"

# ---- edge ----
# 単一の backtick の後に double quote が来ない (= span を開かない) → pass
assert_case "backtick before, dquote after (no span)" 0 "$(mk 'echo `date` "plain"')"

# ---- fail-open (exit=0): 入力不備でユーザ作業を巻き込まない ----
assert_case "empty stdin"                  0 ''
assert_case "no command field"             0 '{"tool_input":{}}'
assert_case "malformed json"               0 '{not-json'

if [ "$fail" -gt 0 ]; then
  echo "" >&2
  echo "FAILED: $fail case(s)" >&2
  exit 1
fi

echo ""
echo "All cases passed."
