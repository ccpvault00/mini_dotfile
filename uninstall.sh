#!/usr/bin/env bash
# mini_dotfile uninstaller: removes the links into this repo (made by stow or install.sh) and the
# marked blocks install.sh added. Your own files and lines stay untouched; backups are listed.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$HOME"
BEGIN='# >>> mini_dotfile >>>'
END='# <<< mini_dotfile <<<'

say() { printf '  %-12s %s\n' "$1" "$2"; }
# bash globbing, not find: minimal systems (rockylinux:8 images) ship without findutils.
package_files() { (cd "$REPO/$1" && shopt -s globstar dotglob nullglob && for f in **; do [ -f "$f" ] && [ ! -L "$f" ] && printf '%s\n' "$f"; done); }

remove_block() {
  local file="$1"
  [ -f "$file" ] && grep -qxF "$BEGIN" "$file" || return 0
  local tmp
  tmp="$(mktemp "${file}.XXXXXX")"
  awk -v b="$BEGIN" -v e="$END" '$0 == b { skip = 1; next } $0 == e { skip = 0; next } !skip' "$file" >"$tmp"
  cat "$tmp" >"$file"
  rm -f "$tmp"
  say "$(basename "$file")" "removed mini_dotfile block"
}

echo "mini_dotfile: uninstalling"
for pkg in shell git tmux nvim; do
  [ -d "$REPO/$pkg" ] || continue
  removed=0
  while IFS= read -r f; do
    dst="$TARGET/$f"
    if [ -L "$dst" ] && [ "$(readlink -f "$dst")" = "$(readlink -f "$REPO/$pkg/$f")" ]; then
      rm "$dst"
      removed=$((removed + 1))
      # Drop directories the links left empty (never ~/.config itself).
      d="$(dirname "$dst")"
      while [ "$d" != "$TARGET" ] && [ "$d" != "$TARGET/.config" ] && rmdir "$d" 2>/dev/null; do d="$(dirname "$d")"; done
    fi
    for b in "$dst".bak-*; do
      if [ -e "$b" ]; then say "$pkg" "backup kept: $b (mv it back to restore)"; fi
    done
  done < <(package_files "$pkg")
  say "$pkg" "removed $removed link(s)"
done

for f in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.tmux.conf"; do
  remove_block "$f"
done
echo "Done. Plugin downloads stay in ~/.local/share/nvim/lazy (rm -rf it to free space)."
