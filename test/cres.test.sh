#!/usr/bin/env bash
# Tests for cres. Runs the real script against a made-up HOME with stand-ins for fzf and claude, so nothing here needs a terminal
# or a Claude account. Run: bash test/cres.test.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home"; mkdir -p "$HOME" "$tmp/bin" "$tmp/work"
cd "$tmp/work"
slug=$(echo "$PWD" | sed 's|[^A-Za-z0-9]|-|g'); dir="$HOME/.claude/projects/$slug"; mkdir -p "$dir"

# fzf stand-in: keeps the rows it was given and picks the first. claude stand-in: records what it was asked to resume.
printf '#!/usr/bin/env bash\ntee "%s/rows.txt" | head -n1\n' "$tmp" > "$tmp/bin/fzf"
printf '#!/usr/bin/env bash\necho "$@" > "%s/resumed.txt"\n' "$tmp" > "$tmp/bin/claude"
chmod +x "$tmp/bin/fzf" "$tmp/bin/claude"
export PATH="$tmp/bin:$PATH"

# Today's terminal session: starts with a prompt record, names its entrypoint a few lines down.
printf '%s\n' '{"type":"last-prompt","lastPrompt":"hello"}' '{"type":"user","entrypoint":"cli","message":{"content":"fix the build"}}' > "$dir/aaaa-terminal-new.jsonl"
# An older terminal session: the first record is a permission state.
printf '%s\n' '{"type":"permission-mode","permissionMode":"default"}' '{"type":"user","entrypoint":"cli","message":{"content":"older work"}}' > "$dir/bbbb-terminal-old.jsonl"
# Programs: claude -p and the SDK.
printf '%s\n' '{"type":"queue-operation"}' '{"type":"user","entrypoint":"sdk-cli","message":{"content":"cron job"}}' > "$dir/cccc-print.jsonl"
printf '%s\n' '{"type":"ai-title","aiTitle":"Agent run"}' '{"type":"user","entrypoint":"sdk-ts","message":{"content":"agent"}}' > "$dir/dddd-sdk.jsonl"
# A file that says nothing about how it started: kept, marked.
printf '%s\n' '{"type":"user","message":{"content":"mystery"}}' > "$dir/eeee-unknown.jsonl"

fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

CRES_LIMIT=20 bash "$here/cres" 2> "$tmp/err.txt"
rows=$(cat "$tmp/rows.txt")
check "a terminal session with a prompt record first is listed"     'grep -q aaaa-terminal-new <<<"$rows"'
check "a terminal session with a permission record first is listed" 'grep -q bbbb-terminal-old <<<"$rows"'
check "a claude -p session is left out"                             '! grep -q cccc-print <<<"$rows"'
check "an SDK session is left out"                                  '! grep -q dddd-sdk <<<"$rows"'
check "a session with no entrypoint is listed with a mark"          'grep -q "? *mystery.*eeee-unknown" <<<"$rows"'
check "a session that names its entrypoint carries no mark"         '! grep -q "? *fix the build" <<<"$rows"'
check "the picked session is resumed by its id"                     'grep -q "^-r " "$tmp/resumed.txt"'

# Nothing names an entrypoint: all are listed, and the user is told why.
rm -f "$dir"/*.jsonl
printf '%s\n' '{"type":"user","message":{"content":"one"}}' > "$dir/ffff.jsonl"
printf '%s\n' '{"type":"user","message":{"content":"two"}}' > "$dir/gggg.jsonl"
bash "$here/cres" 2> "$tmp/err.txt"
check "an unrecognised format lists everything"                     '[ "$(wc -l < "$tmp/rows.txt")" -eq 2 ]'
check "and says the format may have changed"                        'grep -q "format may have changed" "$tmp/err.txt"'

# A folder with only programs' sessions has nothing to resume.
rm -f "$dir"/*.jsonl
printf '%s\n' '{"type":"user","entrypoint":"sdk-cli","message":{"content":"x"}}' > "$dir/hhhh.jsonl"
bash "$here/cres" 2> "$tmp/err.txt"; rc=$?
check "only programs' sessions: exit 1 with a message"              '[ $rc -eq 1 ] && grep -q "no sessions found" "$tmp/err.txt"'
# A name the person gave beats the generated title, the last such name wins, and every row is cut to 60 characters.
rm -f "$dir"/*.jsonl
printf '%s\n' '{"type":"ai-title","aiTitle":"Generated name"}' '{"type":"custom-title","customTitle":"First name"}' '{"type":"custom-title","customTitle":"Second name"}' '{"type":"user","entrypoint":"cli","message":{"content":"hello"}}' > "$dir/titled.jsonl"
printf '%s\n' '{"type":"user","entrypoint":"cli","message":{"content":"'"$(printf 'x%.0s' $(seq 1 100))"'"}}' > "$dir/long.jsonl"
bash "$here/cres" 2> "$tmp/err.txt"
rows=$(cat "$tmp/rows.txt")
check "a name the person gave beats the generated title"            'grep -q "Second name.*titled" <<<"$rows"'
check "the last name wins over an earlier one"                      '! grep -q "First name" <<<"$rows"'
check "the generated title does not show when a name exists"        '! grep -q "Generated name" <<<"$rows"'
check "a long first message is cut to 60 characters"                'grep -q "x\{60\}" <<<"$rows" && ! grep -q "x\{61\}" <<<"$rows"'

# A folder with a dot, an underscore, a space and an accented letter in its path still finds its sessions, whatever the terminal's locale.
odd="$tmp/my.proj_x é y"; mkdir -p "$odd"
oslug=$(cd "$odd" && pwd -P | LC_ALL=C.UTF-8 sed 's|[^A-Za-z0-9]|-|g'); mkdir -p "$HOME/.claude/projects/$oslug"
printf '%s\n' '{"type":"user","entrypoint":"cli","message":{"content":"odd folder work"}}' > "$HOME/.claude/projects/$oslug/odd1.jsonl"
rm -f "$tmp/rows.txt"; (cd "$odd" && LC_ALL=C bash "$here/cres" 2> "$tmp/err.txt")
check "a path with dot, underscore, space and accent finds its sessions" 'grep -q "odd folder work" "$tmp/rows.txt"'

# A symlinked folder is looked up by its real path.
ln -s "$odd" "$tmp/link"; rm -f "$tmp/rows.txt"; (cd "$tmp/link" && bash "$here/cres" 2> "$tmp/err.txt")
check "a symlinked folder is looked up by its real path"            'grep -q "odd folder work" "$tmp/rows.txt"'

# CLAUDE_CONFIG_DIR moves the whole tree.
mkdir -p "$tmp/cfg/projects/$slug"
printf '%s\n' '{"type":"user","entrypoint":"cli","message":{"content":"from the moved tree"}}' > "$tmp/cfg/projects/$slug/moved.jsonl"
rm -f "$tmp/rows.txt"; (cd "$tmp/work" && CLAUDE_CONFIG_DIR="$tmp/cfg" bash "$here/cres" 2> "$tmp/err.txt")
check "CLAUDE_CONFIG_DIR is honoured"                               'grep -q "from the moved tree" "$tmp/rows.txt" && ! grep -q "titled" "$tmp/rows.txt"'

# A first message written as a list of parts shows its text, and the newest generated title wins.
rm -f "$dir"/*.jsonl
printf '%s\n' '{"type":"user","entrypoint":"cli","message":{"content":[{"type":"image"},{"type":"text","text":"look at this picture"}]}}' > "$dir/listed.jsonl"
printf '%s\n' '{"type":"ai-title","aiTitle":"Early title"}' '{"type":"ai-title","aiTitle":"Later title"}' '{"type":"user","entrypoint":"cli","message":{"content":"x"}}' > "$dir/retitled.jsonl"
bash "$here/cres" 2> "$tmp/err.txt"
rows=$(cat "$tmp/rows.txt")
check "a list-shaped first message shows its text"                  'grep -q "look at this picture.*listed" <<<"$rows"'
check "the newest generated title wins"                             'grep -q "Later title.*retitled" <<<"$rows"'

# A missing tool is named, not reported as missing history.
jqbin=$(command -v jq)
mkdir -p "$tmp/nojq" "$tmp/nofzf" "$tmp/noclaude"
cp "$tmp/bin/fzf" "$tmp/bin/claude" "$tmp/nojq/"
ln -s "$jqbin" "$tmp/nofzf/jq"; cp "$tmp/bin/claude" "$tmp/nofzf/"
ln -s "$jqbin" "$tmp/noclaude/jq"; cp "$tmp/bin/fzf" "$tmp/noclaude/"
for t in jq fzf claude; do
  PATH="$tmp/no$t" /bin/bash "$here/cres" 2> "$tmp/err.txt"; rc=$?
  check "a missing $t is named and exits 1"                         '[ $rc -eq 1 ] && grep -q "cres: $t is not installed" "$tmp/err.txt" && ! grep -q "no session" "$tmp/err.txt"'
done
exit $fail
