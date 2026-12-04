#!/usr/bin/env bash
# mini_dotfile installer - the fallback for `stow`; no sudo, safe to re-run.
#
# 1. Links the four packages into ~ (shell git tmux nvim):
#      with GNU stow if it is installed:  stow --no-folding -t ~ <packages>
#      otherwise the same symlinks itself (relative links, identical layout)
#    A package whose target file already exists (and is not ours) is skipped;
#    --force moves such files to <file>.bak-<time> first.
# 2. Does what stow cannot, as marked blocks that uninstall.sh removes:
#      ~/.bashrc (+ ~/.zshrc if present): one line sourcing ~/.config/mini_dotfile/rc.sh
#      ~/.tmux.conf: `source-file ~/.config/tmux/tmux.conf`, only when tmux < 3.1 or ~/.tmux.conf exists
#
# Usage: install.sh [--force] [--no-stow] [package ...]
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$HOME"
BEGIN='# >>> mini_dotfile >>>'
END='# <<< mini_dotfile <<<'
ALL_PACKAGES=(shell git tmux nvim)
FORCE=0
USE_STOW=1
PACKAGES=()

usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; }

for arg in "$@"; do
  case "$arg" in
    --force) FORCE=1 ;;
    --no-stow) USE_STOW=0 ;;
    -h | --help) usage; exit 0 ;;
    -*) echo "unknown option: $arg" >&2; usage >&2; exit 2 ;;
    *)
      if ! { [ -d "$REPO/$arg" ] && [[ " ${ALL_PACKAGES[*]} " == *" $arg "* ]]; }; then
        echo "unknown package: $arg (choose from: ${ALL_PACKAGES[*]})" >&2; exit 2
      fi
      PACKAGES+=("$arg")
      ;;
  esac
done
[ ${#PACKAGES[@]} -gt 0 ] || PACKAGES=("${ALL_PACKAGES[@]}")
command -v stow >/dev/null 2>&1 || USE_STOW=0

say() { printf '  %-12s %s\n' "$1" "$2"; }

# Files of a package, relative to the package root (e.g. .config/git/config).
# bash globbing, not find: minimal systems (rockylinux:8 images) ship without findutils.
package_files() { (cd "$REPO/$1" && shopt -s globstar dotglob nullglob && for f in **; do [ -f "$f" ] && [ ! -L "$f" ] && printf '%s\n' "$f"; done); }

# Is $1 (a path under ~) a symlink into this repo?
is_ours() { [ -L "$1" ] && [ "$(readlink -f "$1")" = "$(readlink -f "$REPO/$2/$3")" ]; }

# Relative path from directory $1 to path $2 (both absolute), like stow writes.
relpath() {
  local from="$1" to="$2" up=""
  while [ "$from" != / ] && [ "${to#"$from"/}" = "$to" ]; do
    from="$(dirname "$from")"
    up="../$up"
  done
  if [ "$from" = / ]; then printf '%s%s\n' "$up" "${to#/}"; else printf '%s%s\n' "$up" "${to#"$from"/}"; fi
}

link_package() {
  local pkg="$1" f dst conflicts=()
  while IFS= read -r f; do
    dst="$TARGET/$f"
    if { [ -e "$dst" ] || [ -L "$dst" ]; } && ! is_ours "$dst" "$pkg" "$f"; then conflicts+=("$dst"); fi
  done < <(package_files "$pkg")

  if [ ${#conflicts[@]} -gt 0 ]; then
    if [ "$FORCE" = 0 ]; then
      say "$pkg" "SKIPPED, already exists: ${conflicts[*]} (re-run with --force to back up and replace)"
      return 0
    fi
    local stamp c
    stamp="$(date +%Y%m%d-%H%M%S)"
    for c in "${conflicts[@]}"; do
      mv "$c" "$c.bak-$stamp"
      say "$pkg" "backed up $c -> $c.bak-$stamp"
    done
  fi

  if [ "$USE_STOW" = 1 ]; then
    stow --no-folding -d "$REPO" -t "$TARGET" -R "$pkg"
    say "$pkg" "linked (stow)"
  else
    while IFS= read -r f; do
      dst="$TARGET/$f"
      mkdir -p "$(dirname "$dst")"
      is_ours "$dst" "$pkg" "$f" || ln -s "$(relpath "$(dirname "$dst")" "$REPO/$pkg/$f")" "$dst"
    done < <(package_files "$pkg")
    say "$pkg" "linked"
  fi
}

# add_block FILE append|prepend LINE...: write LINEs between the markers, once.
add_block() {
  local file="$1" where="$2"
  shift 2
  touch "$file"
  if grep -qxF "$BEGIN" "$file"; then
    say "$(basename "$file")" "already set up"
    return 0
  fi
  local block tmp
  block="$(printf '%s\n' "$BEGIN" "$@" "$END")"
  tmp="$(mktemp "${file}.XXXXXX")"
  if [ "$where" = prepend ]; then
    { printf '%s\n' "$block"; cat "$file"; } >"$tmp"
  else
    { cat "$file"; [ -s "$file" ] && [ -n "$(tail -c1 "$file")" ] && echo; printf '%s\n' "$block"; } >"$tmp"
  fi
  cat "$tmp" >"$file" # keep the original file's inode and permissions
  rm -f "$tmp"
  say "$(basename "$file")" "added mini_dotfile block"
}

# tmux < 3.1 never reads ~/.config/tmux/tmux.conf.
tmux_reads_xdg() {
  local v
  v="$(tmux -V 2>/dev/null | sed -E 's/^tmux (next-)?//; s/[^0-9.].*$//')"
  [ -n "$v" ] || return 0 # no tmux here: nothing to work around
  awk -v v="$v" 'BEGIN { split(v, a, "."); exit !((a[1] + 0) > 3 || ((a[1] + 0) == 3 && (a[2] + 0) >= 1)) }'
}

echo "mini_dotfile: installing ${PACKAGES[*]} from $REPO ($([ "$USE_STOW" = 1 ] && echo "using stow" || echo "stow not used"))"
if [ -n "${XDG_CONFIG_HOME:-}" ] && [ "$XDG_CONFIG_HOME" != "$HOME/.config" ]; then
  echo "  warning: XDG_CONFIG_HOME=$XDG_CONFIG_HOME, but the links go to ~/.config; tools will not see them" >&2
fi

for pkg in "${PACKAGES[@]}"; do
  link_package "$pkg"
done

for pkg in "${PACKAGES[@]}"; do
  case "$pkg" in
    shell)
      # shellcheck disable=SC2016  # written literally into ~/.bashrc, expanded there
      line='[ -f "$HOME/.config/mini_dotfile/rc.sh" ] && . "$HOME/.config/mini_dotfile/rc.sh"'
      add_block "$HOME/.bashrc" append "$line"
      if [ -f "$HOME/.zshrc" ]; then add_block "$HOME/.zshrc" append "$line"; fi
      ;;
    tmux)
      if [ -e "$HOME/.tmux.conf" ] || ! tmux_reads_xdg; then
        add_block "$HOME/.tmux.conf" prepend 'source-file ~/.config/tmux/tmux.conf'
      fi
      ;;
  esac
done

echo
command -v nvim >/dev/null 2>&1 || echo "Note: nvim not found. Without sudo: see 'Installing the tools without sudo' in $REPO/README.md"
if [ -z "$(git config --global user.email || true)" ]; then
  echo "Note: git identity not set on this server:"
  echo "  git config --global user.name 'Your Name'; git config --global user.email 'you@example.org'"
fi
echo "Done. Open a new shell (or: source ~/.bashrc). Inside tmux: tmux source-file ~/.config/tmux/tmux.conf"
