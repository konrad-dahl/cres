# cres

Claude RESume. Drop-in replacement for the broken `/resume` picker in Claude Code. Reads raw JSONL session history, runs `claude -r <id>` for you. About 60 lines of bash. Works on Linux and macOS.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/konrad-dahl/cres/main/install.sh | bash
```

Detects your package manager (apt, dnf, pacman, zypper, apk, brew) and pulls in `jq` and `fzf` if missing. Works on Linux and macOS.

Or via Homebrew:

```bash
brew install konrad-dahl/cres/cres
```

<details>
<summary>Manual install</summary>

Install `jq` and `fzf` yourself, then:

```bash
curl -fsSL https://raw.githubusercontent.com/konrad-dahl/cres/main/cres -o /usr/local/bin/cres
chmod +x /usr/local/bin/cres
```
</details>

## Usage

```
$ cres
resume ▸
↑↓ select · enter resume · esc cancel
  just now   │ check cres                                    │ 1f3fa5f2-…
  15m ago    │ debugging the auth middleware                 │ ec5a0f24-…
  5h ago     │ read session_2026-04-19_enod.md               │ 49d6ed11-…
```

Pick a session, hit enter, you're back in.

## Configuration

Default list size is 20 sessions. Override with `CRES_LIMIT`:

```bash
CRES_LIMIT=100 cres      # one-off
export CRES_LIMIT=100    # add to .bashrc/.zshrc to persist
```

Non-integer or zero values fall back to 20 silently.

## Why

In spring 2026 Claude Code's `/resume` picker had a cluster of bugs. It was not one broken thing but a family of fragile heuristics in the picker's session-validation layer, and hitting any of them made sessions invisible or unselectable. These are the reports, as they stand on 27 December 2026; six were closed as not planned, so a fix was never promised:

- [#49128](https://github.com/anthropics/claude-code/issues/49128) (closed, not planned): `/resume` shows "No conversations found" even with sessions on disk.
- [#51392](https://github.com/anthropics/claude-code/issues/51392) (closed, not planned): Picker sort order, UUID search, and older-format sessions fail to open (affects 2.1.81, 2.1.105, 2.1.114).
- [#41946](https://github.com/anthropics/claude-code/issues/41946) (closed, not planned): Picker doesn't show a valid, recently completed session.
- [#39658](https://github.com/anthropics/claude-code/issues/39658) (closed, not planned): Sessions created after `/clear` are invisible because their first JSONL record is malformed.
- [#46522](https://github.com/anthropics/claude-code/issues/46522) (closed, not planned): Picker hides sessions with mixed `cwd` history (e.g. after a project directory rename).
- [#48513](https://github.com/anthropics/claude-code/issues/48513) (closed, not planned, filed as an enhancement): Picker shows the last message as the preview instead of the first, which is almost always less useful for identifying a session.
- [#42311](https://github.com/anthropics/claude-code/issues/42311) (closed, completed 28 April 2026, a documentation request): `--resume` picker behavior for `claude -p` and SDK sessions is undocumented.

Common thread: the picker trusts its own validation heuristics layered on top of the session files. The files on disk are always fine. Every bug above is a different way the picker's logic can misinterpret or reject them.

`cres` sidesteps the picker entirely. It reads the raw JSONL session journal, filters and labels sessions with explicit rules, and invokes `claude -r <id>` directly. None of the picker code runs.

## How it works

Claude Code stores session history as JSONL files at `~/.claude/projects/<cwd-slug>/` (under `$CLAUDE_CONFIG_DIR/projects/` when that variable is set). The slug is the real path of the folder with every character that is not a letter or a digit turned into `-`, so a dot, an underscore, a space or an accented letter in the path each become one dash. Each file is one full session: user turns, assistant turns, tool calls, permission state, file snapshots.

`cres` does this:

1. Checks that `jq`, `fzf` and `claude` are on the path and names the one that is missing. Then lists `.jsonl` files in your project dir, sorted by mtime.
2. Keeps only sessions a person started in a terminal (the `entrypoint` record near the top of the file is not `sdk-cli` or `sdk-ts`). A file that names no entrypoint is kept and marked `?`.
3. Extracts a title via `jq`: the name you gave the session (`custom-title`, the last one if you renamed it), else the generated `ai-title`, else the first user message. Titles are cut to 60 characters.
4. Pipes into `fzf`.
5. Runs `exec claude -r <selected-id>`.

No config, no state, no daemon.

## The entrypoint filter

If you run headless `claude -p` in the same workspace (MCP servers, background agents, cron tasks, any automation), those sessions end up in the same project directory as your terminal ones. Without filtering they bleed into the resume list.

Claude Code writes how a session was started in a record called `entrypoint`, within the first lines of the file: `cli` for a terminal, `sdk-cli` or `sdk-ts` for a program. `cres` reads the first 50 lines of each file and drops the ones started by a program. The type of the first record is no sign of this: it changed between releases, and a filter on it hid every current session.

The field is internal to Claude Code, so a change of format shows up as more sessions and never as none. A file with no entrypoint is listed with a `?` before its title, and when no file in the folder names one, `cres` says so and lists them all. Run `bash test/cres.test.sh` to check this against made-up session files, and `bash test/install.test.sh` to check that a broken download leaves the installed command as it was.

This behavior is undocumented upstream ([#42311](https://github.com/anthropics/claude-code/issues/42311)), so the filter is `cres`'s take on how the picker should behave here.

## Why bypass instead of wait for fixes

The bugs above are in the picker's validation and rendering layer, not in the session files themselves. Patching one bug doesn't protect you from the next. Reading the journal directly does.

`cres` stays useful as long as the picker has validation heuristics separate from the raw session data. If Anthropic unifies that, swap back.

## Uninstall

```bash
sudo rm /usr/local/bin/cres
```

## License

MIT. See [LICENSE](LICENSE).
