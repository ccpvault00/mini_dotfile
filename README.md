# mini_dotfile

Small, portable add-on settings for **bash/zsh, git, tmux and Neovim** on shared institutional servers.

- **No sudo.** Everything lives in your home directory.
- **Add-on, not replacement.** The installer adds one marked block to `~/.bashrc`, `~/.gitconfig` and `~/.tmux.conf`, and `uninstall.sh` removes exactly that block. Your own settings win over these.
- **Works on old servers.** Tested on Ubuntu 18.04 (tmux 2.6, bash 4.4), Ubuntu 20.04, Ubuntu 24.04 and Rocky Linux 8.
- **Nothing personal.** No identity, hosts or credentials. Set your git name and email per server.

## Install

```bash
git clone https://github.com/ccpvault00/mini_dotfile.git ~/.mini_dotfile
bash ~/.mini_dotfile/install.sh
source ~/.bashrc
```

| File | What the installer does |
|---|---|
| `~/.bashrc` (and `~/.zshrc` if present) | appends a block that sources `shell/rc.sh` |
| `~/.gitconfig` | prepends `[include] path = …/git/gitconfig` |
| `~/.tmux.conf` | prepends `source-file …/tmux/tmux.conf` |
| `~/.config/nvim` | links it to `nvim/`, **only if you have no Neovim config yet**. `--force-nvim` moves an existing config to `~/.config/nvim.bak-<time>` first. |

**Update:** `git -C ~/.mini_dotfile pull`. No reinstall is needed, because the blocks point into the clone.
**Remove:** `bash ~/.mini_dotfile/uninstall.sh`, then `rm -rf ~/.mini_dotfile`.

## What you get

### Shell (`shell/rc.sh`)
Interactive shells only. `scp`, `rsync` and `sftp` stay silent.

| | |
|---|---|
| `ll`, `la`, `l`, `..`, `...` | listing and navigation |
| `vim`, `vi` → `nvim` | when nvim is installed; `EDITOR` follows |
| `g`, `gs`, `gl`, `gd` | git, git status, short log graph, diff |
| `ta [name]` | attach to tmux session `name` (default `main`), or create it |
| `tl` | list tmux sessions |
| `myps` | your processes, biggest memory first |
| `gpus` | GPU use at a glance (when `nvidia-smi` exists) |
| `du1`, `df` | human-readable disk use |

It also adds `~/.local/bin` to PATH, keeps a 50k-line history shared across tmux panes, and runs `stty -ixon` so Ctrl+S no longer freezes the terminal.

### git (`git/gitconfig`)
Aliases: `st`, `co`, `cb`, `br`, `cm`, `cam`, `amend`, `ri`, `undo`, `unstage`, `last`, `lg` (graph log), `nx`, and `sizes [n]` (largest files).
Defaults: `main` as initial branch, `push.autoSetupRemote`, `fetch.prune`, `rerere`, and moved-code colouring in diffs.
**Credentials are cached in memory for 1 hour** (`credential.helper cache`). Never use `credential.helper store` on a shared machine: it writes your token to disk in plain text.

### tmux (`tmux/tmux.conf`)
- Prefix **Ctrl+A**. Mouse on, 50k-line scrollback, vi copy mode (`v` select, `y` copy).
- **Copy over SSH reaches your laptop's clipboard** (OSC 52; most modern terminals support it).
- Splits and new windows open in the current directory. `prefix r` reloads the config.
- **Ctrl+H/J/K/L** move between tmux panes *and* Neovim splits. `prefix Ctrl+L` clears the screen.
- The status bar shows the session name and the **hostname**, so you always know which server you are on.

### Neovim (`nvim/init.lua`, needs Neovim ≥ 0.10)
A lean config with no LSP, Mason or treesitter, which need node, compilers and network access that shared servers often lack.
Plugins (installed automatically on first start): tokyonight, vim-tmux-navigator, fugitive, gitsigns, telescope, which-key, mini (ai, surround, statusline), guess-indent.
If the server cannot reach GitHub, Neovim warns once and still starts with all options and keymaps.

| Key (leader = Space) | |
|---|---|
| `<leader>sf` / `<leader>sg` / `<leader>sw` | find files / grep (needs `rg`) / grep word under cursor |
| `<leader><leader>` | open buffers |
| `<leader>w` | save |
| `]c` / `[c`, `<leader>hp`, `<leader>hb` | next/prev git hunk, preview hunk, blame line |
| `:Git` | fugitive |
| `Esc Esc` (terminal) | leave terminal mode |

Yanks go to your laptop's clipboard over SSH (OSC 52).

## Installing Neovim without sudo

With conda (any server where you have miniconda/miniforge):
```bash
conda create -n nvim --override-channels -c conda-forge nvim
mkdir -p ~/.local/bin && ln -s "$(conda run -n nvim which nvim)" ~/.local/bin/nvim
```
Or with the official build (needs a reasonably recent glibc; if it fails with `GLIBC_2.xx not found`, use conda):
```bash
curl -fL https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz | tar xz -C ~
mkdir -p ~/.local/bin && ln -s ~/nvim-linux-x86_64/bin/nvim ~/.local/bin/nvim
```

## Shared-server etiquette built in
- No secrets in this repo. Set your git identity per server: `git config --global user.name "…"` and `git config --global user.email "…"`.
- Prefer SSH agent forwarding (`ssh -A`) or a passphrase-protected key over leaving unprotected private keys on a shared machine.

## Tests

```bash
bash tests/run.sh       # syntax, shellcheck, tmux/git parsing, install→reinstall→uninstall round trip, Neovim plugins
bash tests/docker.sh    # the same on ubuntu 18.04 / 20.04 / 24.04 and rocky 8 (needs Docker)
```
CI runs both on every push and pull request.

## License
MIT
