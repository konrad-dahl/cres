#!/usr/bin/env bash
set -euo pipefail

REPO="konrad-dahl/cres"
SCRIPT_URL="https://raw.githubusercontent.com/${REPO}/main/cres"
INSTALL_PATH="${CRES_INSTALL_PATH:-/usr/local/bin/cres}"

say()  { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m  %s\n' "$*" >&2; }
die()  { printf '\033[1;31mxx\033[0m  %s\n' "$*" >&2; exit 1; }

missing=()
for dep in jq fzf; do
  command -v "$dep" >/dev/null 2>&1 || missing+=("$dep")
done

# A package manager is needed only when something is missing, and sudo only when we are not root.
if (( ${#missing[@]} > 0 )); then
  AS_ROOT=""
  [ "$(id -u)" = "0" ] || AS_ROOT="sudo"
  if   command -v brew    >/dev/null 2>&1; then PM="brew";   INSTALL="brew install"
  elif command -v apt-get >/dev/null 2>&1; then PM="apt";    INSTALL="$AS_ROOT apt-get install -y"
  elif command -v dnf     >/dev/null 2>&1; then PM="dnf";    INSTALL="$AS_ROOT dnf install -y"
  elif command -v pacman  >/dev/null 2>&1; then PM="pacman"; INSTALL="$AS_ROOT pacman -S --noconfirm"
  elif command -v zypper  >/dev/null 2>&1; then PM="zypper"; INSTALL="$AS_ROOT zypper install -y"
  elif command -v apk     >/dev/null 2>&1; then PM="apk";    INSTALL="$AS_ROOT apk add"
  else die "No supported package manager found. Install ${missing[*]} manually then rerun."
  fi
  say "installing: ${missing[*]} (with $PM)"
  [ "$PM" = "apt" ] && $AS_ROOT apt-get update -qq
  $INSTALL "${missing[@]}"
else
  say "jq and fzf already installed"
fi

command -v claude >/dev/null 2>&1 || warn "claude not on PATH. Install Claude Code from https://claude.com/claude-code"

say "installing cres to $INSTALL_PATH"
# Downloaded to a temporary file and checked, then moved into place in one step, so a broken download
# leaves the installed command as it was.
download=$(mktemp)
trap 'rm -f "$download"' EXIT
curl -fsSL "$SCRIPT_URL" -o "$download" || die "download failed; nothing was changed"
[ "$(head -c 2 "$download")" = '#!' ] && bash -n "$download" 2>/dev/null \
  || die "the download is not a whole script; nothing was changed"

SUDO=""
[ -w "$(dirname "$INSTALL_PATH")" ] || [ "$(id -u)" = "0" ] || SUDO="sudo"
$SUDO cp "$download" "$INSTALL_PATH.new"
$SUDO chmod 755 "$INSTALL_PATH.new"
$SUDO mv -f "$INSTALL_PATH.new" "$INSTALL_PATH"

say "done. run 'cres' in any Claude Code project directory."
