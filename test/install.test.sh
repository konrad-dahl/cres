#!/usr/bin/env bash
# Tests for install.sh. Stand-ins replace curl and the package manager, and the command is installed into a temporary
# folder, so nothing here touches the machine. Run: bash test/install.test.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/dest"
for t in jq fzf claude brew; do printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/$t"; done
# curl stand-in: writes $BODY to the -o file and exits with $RC.
cat > "$tmp/bin/curl" <<'STUB'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do [ "$1" = "-o" ] && out=$2; shift; done
printf '%b' "$BODY" > "$out"
exit "$RC"
STUB
chmod +x "$tmp/bin/"*

fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
run() { BODY=$1 RC=$2 PATH="$tmp/bin:$PATH" CRES_INSTALL_PATH="$tmp/dest/cres" bash "$here/install.sh" > "$tmp/out.txt" 2>&1; }
old='#!/usr/bin/env bash\necho old\n'
reset() { printf '%b' "$old" > "$tmp/dest/cres"; }
kept() { [ "$(cat "$tmp/dest/cres")" = "$(printf '%b' "$old")" ] && [ "$(ls -A "$tmp/dest")" = cres ]; }

reset; run '#!/usr/bin/env bash\nif true; then\n' 18; rc=$?
check "a download that breaks off keeps the old command"          '[ $rc -ne 0 ] && kept'
reset; run '#!/usr/bin/env bash\nif true; then\n' 0; rc=$?
check "a download cut short keeps the old command"                '[ $rc -ne 0 ] && kept'
reset; run '' 0; rc=$?
check "an empty download keeps the old command"                   '[ $rc -ne 0 ] && kept'
reset; run '<html>error</html>\n' 0; rc=$?
check "a page instead of the script keeps the old command"        '[ $rc -ne 0 ] && kept'
reset; run '#!/usr/bin/env bash\necho new\n' 0; rc=$?
check "a good download is installed and runs"                     '[ $rc -eq 0 ] && [ "$("$tmp/dest/cres")" = new ] && [ "$(ls -A "$tmp/dest")" = cres ]'
exit $fail
