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

# --- Shared-server helpers ---
# Your own processes, sorted by memory.
alias myps='ps -u "$USER" -o pid,etime,%cpu,%mem,rss,cmd --sort=-rss | head -20'
# Who is using the GPUs right now (no-op without nvidia-smi).
if command -v nvidia-smi >/dev/null 2>&1; then
  alias gpus='nvidia-smi --query-gpu=index,name,utilization.gpu,memory.used,memory.total --format=csv,noheader'
fi
