# mini_dotfile: shell add-on (bash and zsh).
# Lives at ~/.config/mini_dotfile/rc.sh (stow package `shell`); one line in ~/.bashrc / ~/.zshrc sources it,
# so the server's own rc file stays in charge.
# shellcheck shell=bash

# Interactive shells only: scp/rsync/sftp start non-interactive shells that must stay silent.
case $- in
  *i*) ;;
  *) return 0 ;;
esac

# --- PATH: user-local tools (conda-installed nvim linked here, pip --user, etc.) ---
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

# --- Editor ---
if command -v nvim >/dev/null 2>&1; then
  export EDITOR=nvim
  alias vim='nvim'
  alias vi='nvim'
  # r script.R: the script with an R console beside it (nvim says so if R is missing, e.g. no conda env active).
  alias r='R_AUTO_START=true nvim'
else
  export EDITOR=vim
fi
export VISUAL="$EDITOR"

# Ctrl+S would freeze the terminal (XOFF flow control) and look like a hang.
stty -ixon 2>/dev/null

# --- History: bigger, no duplicates, shared between tmux panes ---
export HISTSIZE=50000
if [ -n "${BASH_VERSION:-}" ]; then
  export HISTFILESIZE=100000
  export HISTCONTROL=ignoreboth:erasedups
  shopt -s histappend checkwinsize
  case "${PROMPT_COMMAND:-}" in
    *"history -a"*) ;;
    *) PROMPT_COMMAND="history -a${PROMPT_COMMAND:+; $PROMPT_COMMAND}" ;;
  esac
elif [ -n "${ZSH_VERSION:-}" ]; then
  export SAVEHIST=100000
  setopt APPEND_HISTORY INC_APPEND_HISTORY HIST_IGNORE_DUPS HIST_IGNORE_SPACE
fi

# --- Listing / navigation ---
alias ll='ls -alFh'
alias la='ls -A'
alias l='ls -CF'
alias ..='cd ..'
alias ...='cd ../..'
alias df='df -h'
alias du1='du -h --max-depth=1 2>/dev/null | sort -h'

# --- git ---
alias g='git'
alias gs='git status -sb'
alias gl='git lg -20'
alias gd='git diff'

# --- tmux: attach to a session or create it (default name "main") ---
ta() { tmux new-session -A -s "${1:-main}"; }
alias tl='tmux ls'

# --- Table viewers: aligned columns, scroll sideways with the arrow keys, q quits; read stdin without a file ---
# Empty cells become "-": column(1) merges consecutive delimiters, which would shift later values left.
# tv: TSV; lines starting with "#" are skipped.
tv() {
  awk 'BEGIN { FS = OFS = "\t" } !/^#/ { for (i = 1; i <= NF; i++) if ($i == "") $i = "-"; print }' "$@" |
    column -t -s $'\t' | less -S
}
# cv: CSV; Python's csv module keeps quoted fields ("a, b") in one cell. UTF-8 whatever the server's locale.
cv() {
  command -v python3 >/dev/null 2>&1 || { echo "cv: needs python3" >&2; return 1; }
  # -I: never import from the current directory, where another user could have left a csv.py.
  python3 -I -c '
import csv, signal, sys
signal.signal(signal.SIGPIPE, signal.SIG_DFL)  # quitting less early is not an error
sys.stdout = open(1, "w", encoding="utf-8", closefd=False)
for name in sys.argv[1:] or [0]:  # 0 = stdin
    with open(name, encoding="utf-8-sig", errors="replace", newline="") as f:
        for row in csv.reader(f):
            print("\t".join(" ".join(c.splitlines()).replace("\t", " ") or "-" for c in row))
' "$@" | column -t -s $'\t' | less -S
}

# --- Shared-server helpers ---
# plots [folder]: the folder's images in a browser, newest first (loopback only, random token in the URL; reach it with
# `ssh -L`). The script sits beside this file in the clone; -I keeps a planted module in the current folder out.
plots() {
  command -v python3 >/dev/null 2>&1 || { echo "plots: needs python3" >&2; return 1; }
  python3 -I "$(dirname "$(readlink -f "$HOME/.config/mini_dotfile/rc.sh")")/plots.py" "$@"
}
# Your own processes, sorted by memory.
alias myps='ps -u "$USER" -o pid,etime,%cpu,%mem,rss,cmd --sort=-rss | head -20'
# Who is using the GPUs right now (no-op without nvidia-smi).
if command -v nvidia-smi >/dev/null 2>&1; then
  alias gpus='nvidia-smi --query-gpu=index,name,utilization.gpu,memory.used,memory.total --format=csv,noheader'
fi
