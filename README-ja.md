# claude-bash-safety

> [English](./README.md) | 日本語

Claude Code プラグイン: 見落としやすい shell パーサ起因のミスを `PreToolUse(Bash)` hook で機械的に検出する軽量プラグイン。現在は **Markdown 風 backtick の誤実行検出** だけを提供。今後、`rm -rf` 対象パスの誤判定や `curl | sh` 警告など、実需が出るたびに hook を 1 つずつ追加する箱として設計している。

## なぜ必要か

Claude Code は Bash ツールの `command` 引数をそのまま `bash -c` に渡す。そのため shell の落とし穴を踏むのが容易で、特に多いのが **Markdown 記法のつもりで書いた backtick** が double quote の中に紛れ込むケース:

```bash
cmux-msg reply X "DR-0004 で `get` を整合性検証として明示しておいた"
```

書き手は Markdown のインラインコードのつもりでも、zsh / bash はこれを **コマンド置換** として解釈し `get` を実行する (通常は `command not found`)。command substitution の結果は **空文字列** に置き換わるので、メッセージは "DR-0004 で  を整合性検証として明示" のように `get` の単語が静かに脱落して送信される。

shell 側にこの解釈を無効化するオプションはない (パーサ仕様の根幹なので)。次善策は **Claude Code 側で機械的に事前検出すること**。本プラグインがそれを提供する。

## インストール

```bash
claude plugin marketplace add kawaz/claude-bash-safety
claude plugin install bash-safety@bash-safety
```

`PreToolUse(Bash)` hook が登録され、すべての Bash コマンドが実行前に `hooks/bash-backtick-check.sh` を通る。検出時は tool 実行を block してエージェントに修正ヒント (`'...'` を使う、または `$(...)` を使う) を返す。

## 検出対象 (現状)

| パターン | 例 | なぜ問題か |
|---|---|---|
| double quote 内の backtick | `echo "result: \`x\`"` | `` `x` `` が `x` をコマンドとして実行し stdout で置換する。Markdown のつもりでも shell は容赦しない |

検出は雑な regex `"[^"]*\`` (double quote が開いて、次の double quote までの間に backtick があるか)。エスケープされた `\`` を double quote 内で使うケース等の偽陽性は稀で、しかも修正ヒント (single quote か `$()` に切り替えろ) はそのケースでも妥当なので無害。

## 修正ヒント

hook は以下を stderr に出して exit 2 (= block):

- **Markdown 風のリテラル**: single quote に切り替え — `'foo `bar` baz'`
- **本当の command substitution**: `$(...)` に切り替え — `"foo $(date) baz"`。POSIX 推奨形式で、ネスト可能・引用符の入れ子が直感的・`$var` と統一感あり、backtick 形式より素直
- **backtick / `$` / quote が混ざる長文**: heredoc を使う — `cmd "$(cat <<'EOF' ... EOF\n)"`

## 「気をつける」では駄目な理由

属人的な注意は仕様上負ける。「Markdown の backtick を shell-safe な quote に書き換えるのを忘れる」という失敗モードは、意識を切らした瞬間に再発する。hook は安全策を **「気をつける」から「踏めない」** に変える。

## 制限とスコープ

- Bash ツール限定 (matcher: `Bash`)
- 雑な regex 1 本のみ。完全な shell パーサではない (深い escape の入れ子等は厳密には扱えない)
- single quote 内の backtick は **検出しない** (literal なので正しい使い方)
- コマンドの自動書き換えはしない。書き手が直す。サイレント書き換えは元のバグより悪い結果を生む

将来追加候補 (実需が出たら issue / PR):

- `rm -rf <path>` で `<path>` がプロジェクトツリー外に解決される場合
- `curl | sh` / `wget | sh` 式のリモート実行警告
- 保護ブランチへの `git push --force`

## ライセンス

[MIT](LICENSE)
