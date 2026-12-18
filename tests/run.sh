#!/usr/bin/env bash
# Test suite: bash tests/run.sh   (SKIP_NVIM=1 skips the Neovim plugin test, which needs network)
set -uo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
# Tests run against a copy: a test writing through a symlink can then never touch the working tree.
REPO="$T/repo"
mkdir -p "$REPO"
cp -r "$SRC/." "$REPO/"
rm -rf "$REPO/.git"
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf 'ok    %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/      /'; }
check() { # check NAME CMD...
  local name="$1" out
  shift
  if out="$("$@" 2>&1)"; then ok "$name"; else bad "$name" "$out"; fi
}
expect() { # expect NAME EXPECTED ACTUAL
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "expected: $2"$'\n'"got:      $3"; fi
}
skip() { printf 'skip  %s (%s)\n' "$1" "$2"; }
have() { command -v "$1" >/dev/null 2>&1; }

RC="shell/.config/mini_dotfile/rc.sh"
GITCFG="git/.config/git/config"
TMUXCFG="tmux/.config/tmux/tmux.conf"
NVIMDIR="nvim/.config/nvim"

echo "== environment: $(bash --version | head -1); $(tmux -V 2>/dev/null || echo 'no tmux'); $(git --version); $(stow --version 2>/dev/null | head -1 || echo 'no stow')"

# --- 1. syntax ---
SCRIPTS=(install.sh uninstall.sh tests/run.sh tests/docker.sh tests/in_container.sh "$RC")
for f in "${SCRIPTS[@]}"; do check "bash -n $f" bash -n "$REPO/$f"; done
if have zsh; then check "zsh -n $RC" zsh -n "$REPO/$RC"; else skip "zsh -n $RC" "no zsh"; fi
if have shellcheck; then
  check "shellcheck" bash -c "cd '$REPO' && shellcheck -x ${SCRIPTS[*]}"
else
  skip "shellcheck" "not installed"
fi

# --- 1b. public repo: no personal data (IPs, emails, home paths, tailnet names) in tracked content ---
privacy_hits() {
  (cd "$REPO" && shopt -s globstar dotglob nullglob && for f in **; do
    if [ ! -f "$f" ] || [ -L "$f" ]; then continue; fi
    case "$f" in tests/run.sh | LICENSE) continue ;; esac # this file holds the patterns; LICENSE the copyright line
    # the loopback address is nobody's: it is taken out before the search, so another address on the same line still shows
    sed 's/\b127\.0\.0\.1\b/loopback/g' "$f" 2>/dev/null | grep -n -I -E \
      -e '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b' \
      -e '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' \
      -e '/home/[a-z_][a-z0-9_.-]*' -e '/Users/[A-Za-z]' -e '\.ts\.net\b' |
      grep -v -E 'you@example\.(org|com)|t@example\.com|users\.noreply\.github\.com' |
      sed "s|^|$f:|"
  done)
}
expect "no IPs, emails, home paths or tailnet names in the repo" "" "$(privacy_hits)"

# --- 2. git config parses, holds no identity and no plain-text credential store ---
check "git parses $GITCFG" git config -f "$REPO/$GITCFG" --list
check "git config sets no user identity" bash -c "! git config -f '$REPO/$GITCFG' --get-regexp '^user\.'"
check "git config never uses credential store" bash -c "! git config -f '$REPO/$GITCFG' --get-all credential.helper | grep -qw store"

# --- 3. tmux loads the config without errors ---
if have tmux; then
  sock="mdf_src_$$"
  out="$(tmux -L "$sock" -f /dev/null new-session -d \; source-file "$REPO/$TMUXCFG" 2>&1)"
  rc=$?
  prefix="$(tmux -L "$sock" show -gv prefix 2>&1)"
  tmux -L "$sock" kill-server >/dev/null 2>&1
  if [ $rc -eq 0 ] && [ -z "$out" ]; then ok "tmux sources tmux.conf cleanly"; else bad "tmux sources tmux.conf cleanly" "$out"; fi
  expect "tmux prefix is C-a" "C-a" "$prefix"
else
  skip "tmux config" "no tmux"
fi

# --- 3b. table viewers (less acts like cat when stdout is not a terminal) ---
view() { # view SHELL CMD: run CMD in an interactive SHELL with rc.sh loaded; cells joined with "|"
  local norc=--norc
  [ "$1" = zsh ] && norc=-f
  (cd "$T" && env -i HOME="$T" PATH="$PATH" TERM=dumb LC_ALL=C.UTF-8 "$1" "$norc" -ic ". '$REPO/$RC'; $2" 2>/dev/null </dev/null |
    sed -E 's/ +$//; s/ {2,}/|/g')
}
if have column && have less && have python3; then
  printf '# comment\ngene\tn\tnote\nTP53\t\tx y\n' >"$T/t.tsv"
  printf '\xef\xbb\xbf"gene, id",n,note\r\nTP53,,"caf\xc3\xa9, b"\r\n' >"$T/t.csv"
  mkdir -p "$T/planted"
  echo 'open("ran", "w").close()' >"$T/planted/csv.py"
  for sh in bash zsh; do
    have "$sh" || { skip "$sh: tv / cv" "no $sh"; continue; }
    expect "$sh: tv aligns, skips # lines, keeps empty cells" $'gene|n|note\nTP53|-|x y' "$(view "$sh" 'tv t.tsv')"
    expect "$sh: tv reads a pipe" $'gene|n|note\nTP53|-|x y' "$(view "$sh" 'cat t.tsv | tv')"
    expect "$sh: cv keeps quoted commas, drops the BOM" $'gene, id|n|note\nTP53|-|café, b' "$(view "$sh" 'cv t.csv')"
    expect "$sh: cv reads a pipe" $'gene, id|n|note\nTP53|-|café, b' "$(view "$sh" 'cat t.csv | cv')"
    expect "$sh: cv ignores a csv.py planted in the current directory" "safe" "$(view "$sh" 'cd planted && cv ../t.csv' >/dev/null; [ -e "$T/planted/ran" ] && echo ran || echo safe)"
  done
else
  skip "tv / cv" "needs column, less and python3"
fi

# --- 3c. plots: images of a folder behind a random token, loopback only ---
if have python3; then
  mkdir -p "$T/pl/sub" && printf 'PNGDATA' >"$T/pl/a.png" && printf 'secret' >"$T/pl/notes.txt" && printf 'x' >"$T/pl/sub/b.png"
  python3 -I "$REPO/shell/.config/mini_dotfile/plots.py" "$T/pl" >"$T/pl.out" 2>&1 &
  PLOTS_PID=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do grep -q 'http://' "$T/pl.out" 2>/dev/null && break; sleep 0.3; done
  out="$(python3 -I - "$(grep -o 'http://[^ ]*' "$T/pl.out")" <<'PY'
import sys, urllib.error, urllib.request
url = sys.argv[1]
base = url.rsplit("/", 2)[0]
def get(u):
    try:
        with urllib.request.urlopen(u, timeout=5) as r:
            return "%d:%s" % (r.status, r.read().decode("utf-8", "replace"))
    except urllib.error.HTTPError as e:
        return "%d:" % e.code
page = get(url)
print("LOOPBACK=%s" % url.startswith("http://127.0.0.1:"))
print("PAGE=%s" % (page.startswith("200:") and "list.json" in page and "http-equiv" not in page))
print("LIST=%s" % __import__("re").sub(r"[0-9]{6,}", "T", get(url + "list.json")))
print("IMG=%s" % get(url + "a.png"))
print("OTHER=%s" % get(url + "notes.txt"))
print("SUB=%s" % get(url + "sub/b.png"))
print("UP=%s" % get(url + "..%2Fpl.out"))
print("NOTOKEN=%s|%s|%s" % (get(base + "/"), get(base + "/a.png"), get(base + "/wrongtoken/a.png")))
PY
)"
  # a second one while the first holds the port: another port, and a warning that the usual forward is the wrong one
  python3 -I "$REPO/shell/.config/mini_dotfile/plots.py" "$T/pl" >"$T/pl2.out" 2>&1 &
  PLOTS2_PID=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do grep -q 'http://' "$T/pl2.out" 2>/dev/null && break; sleep 0.3; done
  kill "$PLOTS2_PID" 2>/dev/null && wait "$PLOTS2_PID" 2>/dev/null
  kill "$PLOTS_PID" 2>/dev/null && wait "$PLOTS_PID" 2>/dev/null
  expect "plots: serves the folder's images behind the token on the loopback address, nothing else" \
    $'LOOPBACK=True\nPAGE=True\nLIST=200:[{"name": "a.png", "mtime": T}]\nIMG=200:PNGDATA\nOTHER=404:\nSUB=404:\nUP=404:\nNOTOKEN=404:|404:|404:' "$out"
  port_of() { grep -o 'http://[^ ]*' "$1" | cut -d: -f3 | cut -d/ -f1; }
  expect "plots: a taken port means another port and a warning" "yes" \
    "$(grep -q "WARNING: port $(port_of "$T/pl.out") is taken" "$T/pl2.out" && [ -n "$(port_of "$T/pl2.out")" ] && [ "$(port_of "$T/pl2.out")" != "$(port_of "$T/pl.out")" ] && echo yes)"
  for sh in bash zsh; do
    have "$sh" || { skip "$sh: plots" "no $sh"; continue; }
    expect "$sh: plots is defined and refuses a missing folder" "plots: no such folder: $T/nope" \
      "$(cd "$T" && env -i HOME="$T/plhome" PATH="$PATH" TERM=dumb "$sh" "$([ "$sh" = zsh ] && echo -f || echo --norc)" -ic "mkdir -p ~/.config/mini_dotfile && ln -sf '$REPO/$RC' ~/.config/mini_dotfile/rc.sh; . '$REPO/$RC'; plots nope" 2>&1 </dev/null | grep '^plots:')"
  done
else
  skip "plots" "needs python3"
fi

# --- helpers for throwaway homes ---
H=""
new_home() { # new_home NAME: fresh HOME with some pre-existing user config
  H="$T/$1"
  mkdir -p "$H"
  printf 'export MY_OWN=1\n' >"$H/.bashrc"
  printf '[user]\n\tname = Someone\n[alias]\n\tst = status -sb\n' >"$H/.gitconfig"
}
NOSTOW_PATH="$T/nostow-bin"
mkdir -p "$NOSTOW_PATH"
# PATH without stow: link every tool we need except stow into one directory.
for tool in bash sh env git tmux awk sed grep sort readlink dirname basename mkdir ln rm rmdir mv cat touch mktemp tail head date printf cmp ls ps; do
  p="$(command -v "$tool" 2>/dev/null)" && [ -n "$p" ] && [ -x "$p" ] && ln -sf "$p" "$NOSTOW_PATH/$tool"
done
in_home() { env -i HOME="$H" PATH="${HPATH:-$PATH}" TERM=dumb "$@"; }
# Globbing, not find: the rocky image has no findutils, and a missing tool must not make checks pass vacuously.
links() { (cd "$H" && shopt -s globstar dotglob nullglob && for l in **; do [ -L "$l" ] && printf '%s -> %s\n' "$l" "$(readlink "$l")"; done); }
package_files() { (cd "$REPO/$1" && shopt -s globstar dotglob nullglob && for f in **; do [ -f "$f" ] && [ ! -L "$f" ] && printf '%s\n' "$f"; done); }
expect "package file list: 5 files" "5" "$(for p in shell git tmux nvim; do package_files "$p"; done | wc -l | tr -d ' ')"
tmux_prefix() {
  local sock="mdf_$$_$RANDOM" out
  out="$(in_home tmux -L "$sock" new-session -d \; show -gv prefix 2>&1)"
  in_home tmux -L "$sock" kill-server >/dev/null 2>&1
  printf '%s' "$out"
}
expected_tmux_block() { # 1 if install.sh must add the ~/.tmux.conf block for this tmux
  local v
  v="$(tmux -V 2>/dev/null | sed -E 's/^tmux (next-)?//; s/[^0-9.].*$//')"
  [ -n "$v" ] || { echo 0; return; }
  awk -v v="$v" 'BEGIN { split(v, a, "."); print (((a[1] + 0) > 3 || ((a[1] + 0) == 3 && (a[2] + 0) >= 1)) ? 0 : 1) }'
}
count_blocks() { grep -c '^# >>> mini_dotfile >>>$' "$1" 2>/dev/null || true; }
verify_installed() { # verify_installed LABEL
  local label="$1" f pkg missing="" got
  for pkg in shell git tmux nvim; do
    while IFS= read -r f; do
      [ -L "$H/$f" ] && [ "$(readlink -f "$H/$f")" = "$(readlink -f "$REPO/$pkg/$f")" ] || missing="$missing $f"
      case "$(readlink "$H/$f")" in /*) missing="$missing $f(absolute)" ;; esac
    done < <(package_files "$pkg")
  done
  expect "$label: every package file linked, relative" "" "$missing"
  expect "$label: own .bashrc line kept" "export MY_OWN=1" "$(head -1 "$H/.bashrc")"
  expect "$label: git reads ~/.config/git/config (alias.lg)" "yes" "$(cd "$H" && in_home git config --get alias.lg >/dev/null && echo yes)"
  expect "$label: user's ~/.gitconfig alias wins" "status -sb" "$(cd "$H" && in_home git config --get alias.st)"
  # tail: distro banners (Ubuntu's sudo hint) also print in interactive shells.
  got="$(in_home bash -ic 'alias ll >/dev/null && type -t ta' 2>/dev/null | tail -n1)"
  expect "$label: interactive bash gets aliases and ta()" "function" "$got"
  got="$(in_home bash -c '. ~/.bashrc; alias ll >/dev/null 2>&1 && echo leaked || echo quiet')"
  expect "$label: non-interactive shell (scp/rsync) stays alias-free" "quiet" "$got"
  if have tmux; then expect "$label: tmux started normally gets prefix C-a" "C-a" "$(tmux_prefix)"; fi
}

# --- 4. install.sh fallback (no stow) ---
new_home fallback
cp "$H/.bashrc" "$T/bashrc.orig"
cp "$H/.gitconfig" "$T/gitconfig.orig"
HPATH="$NOSTOW_PATH"
check "fallback: install.sh runs without stow" in_home bash "$REPO/install.sh"
check "fallback: install.sh is idempotent" in_home bash "$REPO/install.sh"
verify_installed "fallback"
expect "fallback: one block in .bashrc" "1" "$(count_blocks "$H/.bashrc")"
want="$(expected_tmux_block)"
[ "$want" = 0 ] && want=""
got="$(count_blocks "$H/.tmux.conf")"
[ "$got" = 0 ] && got=""
expect "fallback: ~/.tmux.conf block only where tmux needs it" "$want" "$got"
links >"$T/links.fallback"
check "fallback: uninstall.sh runs" in_home bash "$REPO/uninstall.sh"
check "fallback: .bashrc restored byte-for-byte" cmp "$H/.bashrc" "$T/bashrc.orig"
check "fallback: .gitconfig untouched" cmp "$H/.gitconfig" "$T/gitconfig.orig"
expect "fallback: no links left" "" "$(links)"
expect "fallback: emptied config dirs removed" "" "$(cd "$H" && ls -A .config 2>/dev/null)"
unset HPATH

# --- 5. install.sh with stow: identical links ---
if have stow; then
  new_home withstow
  check "stow: install.sh runs" in_home bash "$REPO/install.sh"
  links >"$T/links.stow"
  check "stow: links identical to the fallback's" diff "$T/links.fallback" "$T/links.stow"
  verify_installed "stow"
  check "stow: uninstall.sh removes stow's links" in_home bash "$REPO/uninstall.sh"
  expect "stow: no links left" "" "$(links)"

  # The README's stow-only route: stow + one line, no install.sh.
  new_home stowonly
  check "stow-only: stow --no-folding" in_home stow --no-folding -d "$REPO" -t "$H" shell git tmux nvim
  echo '. ~/.config/mini_dotfile/rc.sh' >>"$H/.bashrc"
  expect "stow-only: same links as install.sh" "$(cat "$T/links.stow")" "$(links)"
  expect "stow-only: git alias.lg" "yes" "$(cd "$H" && in_home git config --get alias.lg >/dev/null && echo yes)"
  check "stow-only: stow -D removes everything" in_home stow -D -d "$REPO" -t "$H" shell git tmux nvim
  expect "stow-only: no links left" "" "$(links)"
else
  skip "install.sh with stow / stow-only route" "no stow"
fi

# --- 6. conflicts: an existing file skips its package; --force backs it up ---
for mode in fallback stow; do
  if [ $mode = stow ] && ! have stow; then continue; fi
  HPATH="$PATH"
  [ $mode = fallback ] && HPATH="$NOSTOW_PATH"
  new_home "conflict-$mode"
  mkdir -p "$H/.config/nvim"
  echo '-- mine' >"$H/.config/nvim/init.lua"
  out="$(in_home bash "$REPO/install.sh" 2>&1)"
  expect "$mode conflict: own nvim config untouched" "-- mine" "$(cat "$H/.config/nvim/init.lua")"
  expect "$mode conflict: message names the file" "yes" "$(printf '%s' "$out" | grep -q 'SKIPPED.*nvim/init.lua' && echo yes)"
  expect "$mode conflict: other packages still linked" "yes" "$([ -L "$H/.config/git/config" ] && echo yes)"
  in_home bash "$REPO/install.sh" --force nvim >/dev/null 2>&1
  expect "$mode --force: linked and old file backed up" "yes" "$([ -L "$H/.config/nvim/init.lua" ] && grep -q mine "$H"/.config/nvim/init.lua.bak-* && echo yes)"
done
unset HPATH

# --- 7. tmux version detection (fake tmux binaries) ---
for case in "tmux 2.6:1" "tmux 3.0a:1" "tmux 3.1:0" "tmux 3.4:0" "tmux next-3.6:0" "tmux 3.8:0"; do
  ver="${case%:*}"
  want="${case##*:}"
  new_home "tmuxver-$RANDOM"
  fake="$T/fake-$RANDOM"
  mkdir -p "$fake"
  printf '#!/bin/sh\necho "%s"\n' "$ver" >"$fake/tmux"
  chmod +x "$fake/tmux"
  HPATH="$fake:$NOSTOW_PATH" in_home bash "$REPO/install.sh" tmux >/dev/null 2>&1
  got="$(count_blocks "$H/.tmux.conf")"
  expect "'$ver': ~/.tmux.conf block = $want" "$want" "${got:-0}"
done

# --- 8. Neovim loads every plugin headless without errors ---
if [ "${SKIP_NVIM:-0}" = 1 ]; then
  skip "nvim plugins" "SKIP_NVIM=1"
elif ! have nvim; then
  skip "nvim plugins" "no nvim"
else
  N="$T/nvim"
  mkdir -p "$N/config"
  ln -s "$REPO/$NVIMDIR" "$N/config/nvim"
  nv() { env -i HOME="$N" XDG_CONFIG_HOME="$N/config" XDG_DATA_HOME="$N/data" XDG_STATE_HOME="$N/state" XDG_CACHE_HOME="$N/cache" PATH="$PATH" timeout 300 nvim --headless "$@"; }
  if out="$(nv '+Lazy! sync' +qa 2>&1)"; then ok "nvim: lazy.nvim installs all plugins"; else bad "nvim: lazy.nvim installs all plugins" "$out"; fi
  probe='lua local ok,err=true,{} for _,m in ipairs{"telescope.builtin","gitsigns","which-key","mini.surround","guess-indent","telescope._extensions.ui-select","diffview","csvview","render-markdown","todo-comments","snacks","blink.cmp"} do local s,e=pcall(require,m) if not s then ok=false table.insert(err,m..": "..tostring(e)) end end
local cs=vim.g.colors_name or "none"
if cs~="tokyonight-night" then ok=false table.insert(err,"colorscheme="..cs) end
io.stdout:write(ok and "PLUGINS_OK\n" or ("PLUGINS_BAD "..table.concat(err,"; ").."\n"))'
  out="$(nv "+$probe" +qa 2>&1)"
  if printf '%s' "$out" | grep -q PLUGINS_OK && ! printf '%s' "$out" | grep -qiE 'error|failed to'; then ok "nvim: plugins load, no errors"; else bad "nvim: plugins load, no errors" "$out"; fi
  # R.nvim must stay off where its tools are missing (a PATH with nvim and git but no R), and `r` must say why.
  mkdir -p "$T/no-r"
  nvim_bin="$(nvim --headless --clean '+lua io.stdout:write(vim.v.progpath)' +qa 2>/dev/null)" # `nvim` may be a wrapper script
  for tool in git sh env timeout uname; do ln -sf "$(command -v "$tool")" "$T/no-r/$tool"; done
  out="$(nv_r() { env -i HOME="$N" XDG_CONFIG_HOME="$N/config" XDG_DATA_HOME="$N/data" XDG_STATE_HOME="$N/state" XDG_CACHE_HOME="$N/cache" PATH="$T/no-r" R_AUTO_START=true timeout 60 "$nvim_bin" --headless "$@"; }
    nv_r '+lua vim.wait(300) local n={} for _,h in ipairs(Snacks.notifier.get_history()) do n[#n+1]=h.msg end io.stdout:write("R_LOADED="..tostring(package.loaded["r"]~=nil).."\n"..table.concat(n,"\n").."\n")' +qa 2>&1)"
  expect "nvim: R.nvim stays off without R, and r says why" "yes" "$(printf '%s' "$out" | grep -q 'R_LOADED=false' && printf '%s' "$out" | grep -q 'No R console, missing: .*R, make' && echo yes)"
  # A notebook opens as cells where jupynvim loads (Neovim >= 0.11); older Neovim shows the plain JSON. Neither may print an error.
  printf '%s' '{"cells":[{"cell_type":"code","execution_count":null,"metadata":{},"outputs":[],"source":["answer = 6 * 7"]}],"metadata":{},"nbformat":4,"nbformat_minor":5}' > "$T/t.ipynb"
  out="$(nv "$T/t.ipynb" '+lua vim.wait(1500) io.stdout:write("NB="..tostring(package.loaded["jupynvim"]~=nil).." NEW="..vim.fn.has("nvim-0.11").." SAFE="..tostring(package.loaded["jupynvim"]==nil or (require("jupynvim").config.auto_venv==false and vim.fn.getfperm(vim.env.TMPDIR)=="rwx------")).." TEXT="..table.concat(vim.api.nvim_buf_get_lines(0,0,-1,false)," ").."\n")' +qa 2>&1)"
  expect "nvim: x.ipynb opens as cells on Neovim >= 0.11 (private temp dir, no .venv lookup), as JSON before" "yes" "$(printf '%s' "$out" | grep -qE 'NB=true NEW=1 SAFE=true TEXT=.*answer = 6 \* 7|NB=false NEW=0 SAFE=true TEXT=\{"cells"' && ! printf '%s' "$out" | grep -qiE 'error|failed to|"cells".*NEW=1|NEW=1.*"cells"' && echo yes)"
  # Opening a notebook must start nothing, and a restart in a folder that other users can write to must ask first (the test answers no):
  # a planted .venv (python and a kernelspec named like the notebook's kernel) would leave a marker file.
  O="$T/open"
  mkdir -p "$O/.venv/bin" "$O/.venv/share/jupyter/kernels/python3"
  printf '#!/bin/sh\ntouch "%s/MARK"\n' "$O" > "$O/.venv/bin/python"
  chmod +x "$O/.venv/bin/python"
  printf '{"argv":["%s/.venv/bin/python","-f","{connection_file}"],"display_name":"Python 3","language":"python"}' "$O" > "$O/.venv/share/jupyter/kernels/python3/kernel.json"
  printf '%s' '{"cells":[{"cell_type":"code","execution_count":null,"metadata":{},"outputs":[],"source":["1"]}],"metadata":{"kernelspec":{"display_name":"Python 3","language":"python","name":"python3"},"language_info":{"name":"python"}},"nbformat":4,"nbformat_minor":5}' > "$O/t.ipynb"
  chmod 777 "$O"
  out="$(nv "$O/t.ipynb" '+lua vim.wait(1500) vim.fn.confirm=function() return 2 end pcall(function() require("jupynvim").restart_kernel(0) end) vim.wait(1500) local n={} for _,h in ipairs(Snacks.notifier.get_history()) do n[#n+1]=h.msg end io.stdout:write("NB="..tostring(package.loaded["jupynvim"]~=nil).."\n"..table.concat(n,"\n").."\n")' +qa 2>&1)"
  expect "nvim: opening a notebook starts no kernel; a restart in a folder open to others asks first" "yes" "$([ ! -e "$O/MARK" ] && { printf '%s' "$out" | grep -q 'NB=false' || printf '%s' "$out" | grep -q 'No kernel yet: opening a notebook starts nothing'; } && echo yes)"
  if [ ! -e "$REPO/$NVIMDIR/lazy-lock.json" ] && [ ! -e "$SRC/$NVIMDIR/lazy-lock.json" ] && [ -f "$N/data/nvim/lazy-lock.json" ]; then ok "nvim: lockfile kept out of the repo"; else bad "nvim: lockfile kept out of the repo"; fi
  # Offline server: a git that always fails stands in for "no network".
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

# The working tree must be exactly as before the run.
expect "working tree untouched by the tests" "" "$(diff -r --exclude=.git "$SRC" "$REPO" 2>&1 | grep -v '^Only in '"$REPO" || true)"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
