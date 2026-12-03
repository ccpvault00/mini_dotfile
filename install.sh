#!/usr/bin/env bash
# mini_dotfile installer: no sudo, safe to re-run.
# It never replaces your own config files; it adds one marked block to each, which uninstall.sh removes:
#   ~/.bashrc (and ~/.zshrc if present)  -> sources shell/rc.sh        (appended)
#   ~/.gitconfig                          -> includes git/gitconfig     (prepended: your settings win)
#   ~/.tmux.conf                          -> source-file tmux/tmux.conf (prepended: your settings win)
#   ~/.config/nvim                        -> symlink to nvim/ (only if you have no nvim config yet;
#                                            --force-nvim moves an existing one to a timestamped backup)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BEGIN='# >>> mini_dotfile >>>'
END='# <<< mini_dotfile <<<'
FORCE_NVIM=0

usage() { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; echo; echo "Usage: $0 [--force-nvim]"; }

for arg in "$@"; do
  case "$arg" in
    --force-nvim) FORCE_NVIM=1 ;;
    -h | --help) usage; exit 0 ;;
    *) echo "unknown option: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

say() { printf '  %-14s %s\n' "$1" "$2"; }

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

echo "mini_dotfile: installing from $REPO"

add_block "$HOME/.bashrc" append "[ -f \"$REPO/shell/rc.sh\" ] && . \"$REPO/shell/rc.sh\""
if [ -f "$HOME/.zshrc" ]; then
  add_block "$HOME/.zshrc" append "[ -f \"$REPO/shell/rc.sh\" ] && . \"$REPO/shell/rc.sh\""
fi
add_block "$HOME/.gitconfig" prepend '[include]' "	path = $REPO/git/gitconfig"
add_block "$HOME/.tmux.conf" prepend "source-file $REPO/tmux/tmux.conf"

nvim_dir="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
mkdir -p "$(dirname "$nvim_dir")"
if [ -L "$nvim_dir" ] && [ "$(readlink "$nvim_dir")" = "$REPO/nvim" ]; then
  say nvim "already linked"
elif [ -e "$nvim_dir" ] || [ -L "$nvim_dir" ]; then
  if [ "$FORCE_NVIM" = 1 ]; then
    backup="$nvim_dir.bak-$(date +%Y%m%d-%H%M%S)"
    mv "$nvim_dir" "$backup"
    ln -s "$REPO/nvim" "$nvim_dir"
    say nvim "linked; your old config is in $backup"
  else
    say nvim "SKIPPED: $nvim_dir exists (re-run with --force-nvim to back it up and replace it)"
  fi
else
  ln -s "$REPO/nvim" "$nvim_dir"
  say nvim "linked $nvim_dir -> $REPO/nvim"
fi

echo
command -v nvim >/dev/null 2>&1 || echo "Note: nvim not found. Without sudo: see 'Installing Neovim' in $REPO/README.md"
if [ -z "$(git config --global user.email || true)" ]; then
  echo "Note: git identity not set on this server:"
  echo "  git config --global user.name 'Your Name'; git config --global user.email 'you@example.org'"
fi
echo "Done. Open a new shell (or: source ~/.bashrc). Inside tmux: tmux source-file ~/.tmux.conf"
