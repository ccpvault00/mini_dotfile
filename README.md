# mini_dotfile

My portable bash/zsh, git, tmux and Neovim add-ons for shared servers. No sudo, nothing personal.

## Install

```bash
git clone https://github.com/ccpvault00/mini_dotfile.git ~/.mini_dotfile
cd ~/.mini_dotfile
bash install.sh              # stow if present, else plain symlinks; --force backs up conflicts
```

By hand with stow:
```bash
stow --no-folding -t ~ shell git tmux nvim                     # always --no-folding
echo '. ~/.config/mini_dotfile/rc.sh' >> ~/.bashrc
echo 'source-file ~/.config/tmux/tmux.conf' >> ~/.tmux.conf    # only if tmux < 3.1 or ~/.tmux.conf exists
```

- Update: `git -C ~/.mini_dotfile pull`
- Remove: `bash ~/.mini_dotfile/uninstall.sh`
- Then: `git config --global user.name/user.email` (identity is never in this repo)

## Tools without sudo

```bash
conda create -n tools --override-channels -c conda-forge stow git nvim tmux
mkdir -p ~/.local/bin
for t in stow git nvim tmux; do ln -sf "$(conda info --base)/envs/tools/bin/$t" ~/.local/bin/$t; done
tmux kill-server   # if an old system tmux server is running
```

## Cheat sheet

- **shell**: `ll la l .. ...`, `g gs gl gd`, `ta [name]` (attach/create tmux), `tl`, `myps`, `gpus`, `du1`, `df`; vim → nvim; Ctrl+S no longer freezes
- **git**: `st co cb br cm cam amend ri undo unstage last lg nx sizes`; credentials cached 1 h in memory (never `credential.helper store`)
- **tmux**: prefix Ctrl+A, mouse, vi copy (`v`/`y`, OSC 52 to laptop clipboard), `prefix r` reload, Ctrl+H/J/K/L across panes and nvim splits, `prefix Ctrl+L` clear
- **nvim** (≥ 0.10, no LSP): leader Space; `sf` files, `sg` grep, `sw` word, `<leader><leader>` buffers, `w` save; `]c [c` hunks, `hp` preview, `hb` blame; `:Git`

## Tests

```bash
bash tests/run.sh      # local suite
bash tests/docker.sh   # ubuntu 18.04/20.04/24.04, rocky 8
```
