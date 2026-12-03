#!/usr/bin/env bash
# Test suite: bash tests/run.sh   (SKIP_NVIM=1 skips the Neovim plugin test, which needs network)
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf 'ok    %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/      /'; }
check() { # check NAME CMD...
  local name="$1" out
  shift
  if out="$("$@" 2>&1)"; then ok "$name"; else bad "$name" "$out"; fi
}
skip() { printf 'skip  %s (%s)\n' "$1" "$2"; }

echo "== environment: $(bash --version | head -1); $(tmux -V 2>/dev/null || echo 'no tmux'); $(git --version)"

# --- 1. syntax ---
for f in install.sh uninstall.sh tests/run.sh tests/docker.sh tests/in_container.sh shell/rc.sh; do
  check "bash -n $f" bash -n "$REPO/$f"
done
if command -v zsh >/dev/null 2>&1; then check "zsh -n shell/rc.sh" zsh -n "$REPO/shell/rc.sh"; else skip "zsh -n shell/rc.sh" "no zsh"; fi
if command -v shellcheck >/dev/null 2>&1; then
  check "shellcheck" shellcheck -x "$REPO/install.sh" "$REPO/uninstall.sh" "$REPO/shell/rc.sh" "$REPO/tests/run.sh" "$REPO/tests/docker.sh"
else
  skip "shellcheck" "not installed"
fi

# --- 2. git config parses and keeps no identity / no plain-text credential store ---
check "git parses git/gitconfig" git config -f "$REPO/git/gitconfig" --list
check "gitconfig sets no user identity" bash -c "! git config -f '$REPO/git/gitconfig' --get-regexp '^user\.'"
check "gitconfig never uses credential store" bash -c "! git config -f '$REPO/git/gitconfig' --get-all credential.helper | grep -qw store"

# --- 3. tmux loads the config without errors ---
if command -v tmux >/dev/null 2>&1; then
  sock="mini_dotfile_test_$$"
  tmux_out="$(tmux -L "$sock" -f /dev/null new-session -d \; source-file "$REPO/tmux/tmux.conf" 2>&1)"
  tmux_rc=$?
  prefix="$(tmux -L "$sock" show -gv prefix 2>&1)"
  tmux -L "$sock" kill-server >/dev/null 2>&1
  if [ $tmux_rc -eq 0 ] && [ -z "$tmux_out" ]; then ok "tmux sources tmux.conf cleanly"; else bad "tmux sources tmux.conf cleanly" "$tmux_out"; fi
  if [ "$prefix" = "C-a" ]; then ok "tmux prefix is C-a"; else bad "tmux prefix is C-a" "got: $prefix"; fi
else
  skip "tmux config" "no tmux"
fi

# --- 4. install / re-install / uninstall in a throwaway HOME ---
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
H="$T/home"
mkdir -p "$H/.config"
printf 'export MY_OWN=1\n' >"$H/.bashrc"
printf '[user]\n\tname = Someone\n[alias]\n\tst = status -sb\n' >"$H/.gitconfig"
cp "$H/.bashrc" "$T/bashrc.orig"
cp "$H/.gitconfig" "$T/gitconfig.orig"
run_home() { env -i HOME="$H" PATH="$PATH" TERM=dumb "$@"; }

check "install.sh runs" run_home bash "$REPO/install.sh"
check "install.sh is idempotent" run_home bash "$REPO/install.sh"
for f in .bashrc .gitconfig .tmux.conf; do
  n="$(grep -c '^# >>> mini_dotfile >>>$' "$H/$f")"
  if [ "$n" = 1 ]; then ok "one block in $f after two installs"; else bad "one block in $f after two installs" "found $n"; fi
done
check "own .bashrc lines kept" grep -qx 'export MY_OWN=1' "$H/.bashrc"
got="$(run_home git config --global --includes alias.lg)"
if [ -n "$got" ]; then ok "git include active (alias.lg)"; else bad "git include active (alias.lg)"; fi
got="$(run_home git config --global --includes alias.st)"
if [ "$got" = "status -sb" ]; then ok "user's own git alias wins over include"; else bad "user's own git alias wins over include" "got: $got"; fi
# shellcheck disable=SC2016  # expanded by the inner shell on purpose
got="$(run_home bash -ic 'alias ll; type -t ta; echo "EDITOR=$EDITOR"' 2>/dev/null)"
if printf '%s' "$got" | grep -q "alias ll=" && printf '%s' "$got" | grep -qx function; then
  ok "interactive bash gets aliases and ta()"
else
  bad "interactive bash gets aliases and ta()" "$got"
fi
got="$(run_home bash -c '. ~/.bashrc; alias ll 2>&1 || echo none')"
if [ "$got" = "none" ] || printf '%s' "$got" | grep -q 'not found'; then
  ok "non-interactive shell (scp/rsync) stays quiet and alias-free"
else
  bad "non-interactive shell (scp/rsync) stays quiet and alias-free" "$got"
fi
if [ "$(readlink "$H/.config/nvim")" = "$REPO/nvim" ]; then ok "nvim config linked"; else bad "nvim config linked"; fi
if command -v tmux >/dev/null 2>&1; then
  sock="mini_dotfile_home_$$"
  out="$(run_home tmux -L "$sock" new-session -d \; show -gv prefix 2>&1)"
  run_home tmux -L "$sock" kill-server >/dev/null 2>&1
  if [ "$out" = "C-a" ]; then ok "tmux via ~/.tmux.conf gets prefix C-a"; else bad "tmux via ~/.tmux.conf gets prefix C-a" "$out"; fi
fi

# An existing nvim config is left alone unless --force-nvim.
rm "$H/.config/nvim"
mkdir -p "$H/.config/nvim"
echo '-- mine' >"$H/.config/nvim/init.lua"
run_home bash "$REPO/install.sh" >/dev/null 2>&1
if [ -d "$H/.config/nvim" ] && [ ! -L "$H/.config/nvim" ]; then ok "existing nvim config not replaced"; else bad "existing nvim config not replaced"; fi
run_home bash "$REPO/install.sh" --force-nvim >/dev/null 2>&1
if [ -L "$H/.config/nvim" ] && ls -d "$H"/.config/nvim.bak-* >/dev/null 2>&1; then ok "--force-nvim backs up and links"; else bad "--force-nvim backs up and links"; fi

check "uninstall.sh runs" run_home bash "$REPO/uninstall.sh"
check ".bashrc restored byte-for-byte" cmp "$H/.bashrc" "$T/bashrc.orig"
check ".gitconfig restored byte-for-byte" cmp "$H/.gitconfig" "$T/gitconfig.orig"
if [ ! -s "$H/.tmux.conf" ]; then ok ".tmux.conf left empty"; else bad ".tmux.conf left empty" "$(cat "$H/.tmux.conf")"; fi
if [ ! -e "$H/.config/nvim" ]; then ok "nvim link removed"; else bad "nvim link removed"; fi

# --- 5. Neovim loads every plugin headless without errors ---
if [ "${SKIP_NVIM:-0}" = 1 ]; then
  skip "nvim plugins" "SKIP_NVIM=1"
elif ! command -v nvim >/dev/null 2>&1; then
  skip "nvim plugins" "no nvim"
else
  N="$T/nvim"
  mkdir -p "$N/config"
  ln -s "$REPO/nvim" "$N/config/nvim"
  nv() { env -i HOME="$N" XDG_CONFIG_HOME="$N/config" XDG_DATA_HOME="$N/data" XDG_STATE_HOME="$N/state" XDG_CACHE_HOME="$N/cache" PATH="$PATH" timeout 300 nvim --headless "$@"; }
  out="$(nv '+Lazy! sync' +qa 2>&1)"
  rc=$?
  if [ $rc -eq 0 ]; then ok "nvim: lazy.nvim installs all plugins"; else bad "nvim: lazy.nvim installs all plugins" "$out"; fi
  probe='lua local ok,err=true,{} for _,m in ipairs{"telescope.builtin","gitsigns","which-key","mini.surround","guess-indent"} do local s,e=pcall(require,m) if not s then ok=false table.insert(err,m..": "..tostring(e)) end end
local cs=vim.g.colors_name or "none"
if cs~="tokyonight-night" then ok=false table.insert(err,"colorscheme="..cs) end
io.stdout:write(ok and "PLUGINS_OK\n" or ("PLUGINS_BAD "..table.concat(err,"; ").."\n"))'
  out="$(nv "+$probe" +qa 2>&1)"
  if printf '%s' "$out" | grep -q PLUGINS_OK && ! printf '%s' "$out" | grep -qi 'error'; then ok "nvim: plugins load, no errors"; else bad "nvim: plugins load, no errors" "$out"; fi
  if [ ! -e "$REPO/nvim/lazy-lock.json" ] && [ -f "$N/data/nvim/lazy-lock.json" ]; then ok "nvim: lockfile kept out of the repo"; else bad "nvim: lockfile kept out of the repo"; fi
  # Offline server: a git that always fails stands in for "no network", so lazy.nvim cannot be
  # cloned -> warning, but options still apply and nvim exits 0.
  rm -rf "$N/data"
  mkdir -p "$T/offline"
  printf '#!/bin/sh\necho "fatal: unable to access github.com" >&2\nexit 128\n' >"$T/offline/git"
  chmod +x "$T/offline/git"
  out="$(PATH="$T/offline:$PATH" nv '+lua io.stdout:write("NUMBER="..tostring(vim.o.number).."\n")' +qa 2>&1)"
  if printf '%s' "$out" | grep -q 'NUMBER=true' && printf '%s' "$out" | grep -q 'running without plugins'; then
    ok "nvim: offline it warns and still applies options"
  else
    bad "nvim: offline it warns and still applies options" "$out"
  fi
fi

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
