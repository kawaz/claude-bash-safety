# claude-bash-safety

> English | [日本語](./README-ja.md)

Claude Code plugin: lightweight `PreToolUse(Bash)` hooks that catch easy-to-miss shell parser footguns. Currently ships one hook — Markdown-style backtick mis-execution detection — and is designed as a home for additional Bash-side safety checks (e.g. accidental `rm -rf` of unintended paths, `curl | sh` warnings) as concrete needs arise.

## Why

Claude Code happily passes whatever string you put in the Bash tool's `command` argument straight to `bash -c`. That makes it trivial to commit easy-to-miss shell parser bugs, the most common one being **Markdown-style backticks** accidentally left inside a double-quoted string:

```bash
cmux-msg reply X "DR-0004 で `get` を整合性検証として明示しておいた"
```

The author's intent was a Markdown inline-code span. zsh / bash see it as **command substitution** — it runs `get` as a command (which usually fails with `command not found`) and silently replaces the backticked region with that command's stdout (= empty), so the message goes out with the word `get` quietly missing.

There is no shell option to disable backtick command substitution (it is part of the parser). The next best thing is a **mechanical pre-flight check on the Claude Code side**, which is what this plugin provides.

## Install

```bash
claude plugin marketplace add kawaz/claude-bash-safety
claude plugin install bash-safety@bash-safety
```

The plugin registers a `PreToolUse(Bash)` hook. Every Bash command goes through `hooks/bash-backtick-check.sh` before execution; on a hit the tool call is blocked and the agent is shown a recovery hint (use `'...'`, or `$(...)` for real substitution).

## What it catches (current)

| Pattern | Example | Why it bites |
|---|---|---|
| Backtick inside double-quoted string | `echo "result: \`x\`"` | `` `x` `` runs `x` as a command and substitutes its stdout, even when the author meant Markdown inline code |

Detection is intentionally fuzzy: the regex is `"[^"]*\``, which fires whenever a double-quote opens a span containing a backtick before the next double-quote. False positives (e.g. an explicitly-escaped `` \` `` inside double quotes) are rare and harmless — the recovery hint suggests switching to single quotes or `$()`, which is good advice in both cases.

## Recovery

The hook prints the following hint and exits 2 (= block):

- **Literal Markdown-style code**: switch to single quotes — `'foo `bar` baz'`
- **Real command substitution**: switch to `$(...)` — `"foo $(date) baz"`. POSIX-recommended over backticks anyway: nestable, plays nicely with quoting, syntactically aligned with `$var`.
- **Long messages with backticks / `$` / quotes**: use a heredoc — `cmd "$(cat <<'EOF' ... EOF\n)"`.

## Why not just be careful

Manual care fails by definition: the bug is "I typed a Markdown backtick instead of a shell-aware quote", and the same failure mode reappears the moment you stop thinking about it. Hooks turn the safety story from *vigilance* into *unavoidable*.

## Limitations / scope

- Bash tool only (matcher: `Bash`)
- Single fuzzy regex; not a full shell parser. Patterns like deeply-nested escapes are not handled precisely
- Single-quote-with-backtick is *not* flagged (it's literal in single quotes — not a bug)
- The plugin doesn't try to auto-rewrite the command. The author has to fix it themselves; that's deliberate (silent rewrites would be worse than the original bug)

Future hooks to consider (open an issue or PR):

- `rm -rf <path>` where `<path>` resolves outside the project tree
- `curl | sh` / `wget | sh` style remote-execution
- `git push --force` to protected branches

## License

[MIT](LICENSE)
