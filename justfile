# Claude Code Plugin: bash-safety

default:
    @just --list

# shellcheck (hooks/ + tests/ 配下の .sh を検査)
lint:
    shellcheck hooks/*.sh tests/*.sh

# hook の検出ロジックを検証 (block/pass/edge/fail-open)
test:
    bash tests/bash-backtick-check.test.sh

# プラグイン manifest の検証
validate:
    claude plugin validate .

# バージョン表示 (plugin.json と marketplace.json は同期)
version:
    @jq -r '.version' .claude-plugin/plugin.json

# @ が empty (未コミット変更なし) であることを検証
ensure-clean:
    test "$(jj log -r @ --no-graph -T 'empty')" = "true"

# plugin.json と marketplace.json の version 一致チェック
check-versions:
    @test "$(jq -r '.version' .claude-plugin/plugin.json)" = "$(jq -r '.metadata.version' .claude-plugin/marketplace.json)" \
        || { echo "ERROR: plugin.json と marketplace.json のバージョンが不一致です" >&2; exit 1; }

# 翻訳ペア (*-ja.md / *.md) の整合性チェック (~/.claude/rules/docs-structure.md テンプレ)
check-translations: ensure-clean
    #!/usr/bin/env bash
    set -euo pipefail
    die() { echo "$*" >&2; exit 1; }
    file_ts() {
        local f="$1"
        if [ -d .jj ]; then
            jj log --no-graph -T 'committer.timestamp().format("%s")' \
                -r "latest(::@ & files('$f'))" 2>/dev/null || echo 0
        else
            git log -1 --format=%ct -- "$f" 2>/dev/null || echo 0
        fi
    }
    while IFS= read -r ja; do
        en="${ja/-ja/}"
        [ -f "$en" ] || die "ERROR: $ja exists but $en is missing"
        head -5 "$ja" | grep -qF "> [English](./${en##*/}) | 日本語" \
            || die "ERROR: $ja: missing '> [English](./${en##*/}) | 日本語' link near the top"
        head -5 "$en" | grep -qF "> English | [日本語](./${ja##*/})" \
            || die "ERROR: $en: missing '> English | [日本語](./${ja##*/})' link near the top"
        ja_ts=$(file_ts "$ja")
        en_ts=$(file_ts "$en")
        [ "$ja_ts" -le "$en_ts" ] \
            || die "ERROR: $ja was updated after $en. Update the English translation before pushing."
    done < <(find . -name '*-ja.md' -not -path './.git/*' -not -path './.jj/*')

# version bump (plugin.json + marketplace.json を同時更新)
# bump-semver が手元にあるなら以下 1 行で済むが (`bump-semver "$LEVEL" .claude-plugin/plugin.json --write` だが
# marketplace.json は $.metadata.version で nested なので現バージョンの bump-semver では未対応)、
# ここでは jq で両ファイルを直接更新する。
bump-version level="patch":
    #!/usr/bin/env bash
    set -euo pipefail
    CURRENT=$(jq -r '.version' .claude-plugin/plugin.json)
    IFS='.' read -r major minor patch <<< "$CURRENT"
    case "{{level}}" in
        major) major=$((major+1)); minor=0; patch=0 ;;
        minor) minor=$((minor+1)); patch=0 ;;
        patch) patch=$((patch+1)) ;;
        *) echo "ERROR: level must be patch|minor|major" >&2; exit 1 ;;
    esac
    NEW="$major.$minor.$patch"
    jq --arg v "$NEW" '.version = $v' .claude-plugin/plugin.json > tmp.$$.json && mv tmp.$$.json .claude-plugin/plugin.json
    jq --arg v "$NEW" '.metadata.version = $v' .claude-plugin/marketplace.json > tmp.$$.json && mv tmp.$$.json .claude-plugin/marketplace.json
    echo "Version bumped: $CURRENT -> $NEW"

# push (lint + test + validate + version 一致 + 翻訳整合性チェック後に @- を push)
push: ensure-clean lint test validate check-versions check-translations
    jj bookmark advance main --to @-
    jj git push --bookmark main
