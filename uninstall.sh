#!/usr/bin/env bash
# mini_dotfile uninstaller: removes exactly what install.sh added. Your own lines stay untouched.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BEGIN='# >>> mini_dotfile >>>'
END='# <<< mini_dotfile <<<'

say() { printf '  %-14s %s\n' "$1" "$2"; }

remove_block() {
  local file="$1"
  if [ ! -f "$file" ] || ! grep -qxF "$BEGIN" "$file"; then
    say "$(basename "$file")" "nothing to remove"
    return 0
  fi
  local tmp
  tmp="$(mktemp "${file}.XXXXXX")"
  awk -v b="$BEGIN" -v e="$END" '$0 == b { skip = 1; next } $0 == e { skip = 0; next } !skip' "$file" >"$tmp"
  cat "$tmp" >"$file"
  rm -f "$tmp"
  say "$(basename "$file")" "removed mini_dotfile block"
}

echo "mini_dotfile: uninstalling"
for f in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.gitconfig" "$HOME/.tmux.conf"; do
  remove_block "$f"
done

nvim_dir="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
if [ -L "$nvim_dir" ] && [ "$(readlink "$nvim_dir")" = "$REPO/nvim" ]; then
  rm "$nvim_dir"
  say nvim "removed link"
  # Glob, not find: minimal images (rockylinux:8) ship without findutils. Timestamps sort lexically.
  latest=""
  for b in "$nvim_dir".bak-*; do [ -e "$b" ] && latest="$b"; done
  if [ -n "$latest" ]; then
    say "" "a backup exists: mv '$latest' '$nvim_dir' to restore it"
  fi
else
  say nvim "not linked by mini_dotfile, left alone"
fi
echo "Done. Plugin downloads stay in ~/.local/share/nvim/lazy (rm -rf it to free space)."
