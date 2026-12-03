# mini_dotfile

Small, portable settings for **bash/zsh, git, tmux and Neovim** on shared institutional servers.

- **GNU stow packages.** Everything lives under `~/.config`, so nothing collides with the server's own `~/.bashrc` or `~/.gitconfig`.
- **No sudo.** Stow, git, tmux and Neovim themselves can be installed without root as well (see [below](#installing-the-tools-without-sudo)).
- **`install.sh` is the fallback** for servers without stow or with old tmux. It creates the same links and adds the two lines stow cannot.
- **Tested** on Ubuntu 18.04 (tmux 2.6, bash 4.4), Ubuntu 20.04 and 24.04, and Rocky Linux 8 (no stow, no `find`).
- **Nothing personal:** no identity, hosts or credentials.

## Install

```bash
git clone https://github.com/ccpvault00/mini_dotfile.git ~/.mini_dotfile
cd ~/.mini_dotfile
```

**With stow:**
```bash
stow --no-folding -t ~ shell git tmux nvim
echo '. ~/.config/mini_dotfile/rc.sh' >> ~/.bashrc
```
On **tmux older than 3.1**, or if you already have a `~/.tmux.conf`, also add this line, because tmux reads `~/.config/tmux/tmux.conf` only when 3.1+ finds no `~/.tmux.conf`:
```bash
echo 'source-file ~/.config/tmux/tmux.conf' >> ~/.tmux.conf
```
Always use `--no-folding`. Without it, stow may link a whole directory such as `~/.config/git` into the clone, and other programs would then write files into your repo.

**Without stow, or to have all of that done for you:**
```bash
bash install.sh            # uses stow when installed, otherwise creates the same links itself
bash install.sh nvim       # only some packages
bash install.sh --force    # move conflicting files to <file>.bak-<time>, then link
```
If one of the target files already exists (for example your own `~/.config/nvim/init.lua`), that package is skipped and the others are still installed.

**Update:** `git -C ~/.mini_dotfile pull`. The links point into the clone, so there's nothing to redo.
**Remove:** `bash ~/.mini_dotfile/uninstall.sh`. It removes the links, whether stow or `install.sh` made them, and the lines it added. It lists any backups. Or by hand: `stow -D -t ~ shell git tmux nvim` and delete the line from `~/.bashrc`.

## The packages

| Package | Linked to | How the tool picks it up |
|---|---|---|
| `shell` | `~/.config/mini_dotfile/rc.sh` | one line in `~/.bashrc` / `~/.zshrc` sources it |
| `git` | `~/.config/git/config` | git always reads it, then `~/.gitconfig`, so **your own settings win** |
| `tmux` | `~/.config/tmux/tmux.conf` | tmux ≥ 3.1 reads it when there's no `~/.tmux.conf`; otherwise via one `source-file` line |
| `nvim` | `~/.config/nvim/init.lua` | standard Neovim location |

### Shell (`rc.sh`)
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

### git
Aliases: `st`, `co`, `cb`, `br`, `cm`, `cam`, `amend`, `ri`, `undo`, `unstage`, `last`, `lg` (graph log), `nx`, and `sizes [n]` (largest files).
Defaults: `main` as initial branch, `push.autoSetupRemote`, `fetch.prune`, `rerere`, and moved-code colouring in diffs.
**Credentials are cached in memory for 1 hour** (`credential.helper cache`). Never use `credential.helper store` on a shared machine: it writes your token to disk in plain text.
Set your identity per server: `git config --global user.name "…"` and `git config --global user.email "…"`.

### tmux
- Prefix **Ctrl+A**. Mouse on, 50k-line scrollback, vi copy mode (`v` select, `y` copy).
- **Copy over SSH reaches your laptop's clipboard** (OSC 52; most modern terminals support it).
- Splits and new windows open in the current directory. `prefix r` reloads the config.
- **Ctrl+H/J/K/L** move between tmux panes *and* Neovim splits. `prefix Ctrl+L` clears the screen.
- The status bar shows the session name and the **hostname**, so you always know which server you are on.

### Neovim (needs Neovim ≥ 0.10)
A lean config with no LSP, Mason or treesitter, which need node, compilers and network access that shared servers often lack.
Plugins (installed automatically on first start): tokyonight, vim-tmux-navigator, fugitive, gitsigns, telescope, which-key, mini (ai, surround, statusline), guess-indent. The plugin lockfile is kept in `~/.local/share/nvim`, so your clone stays clean.
If the server cannot reach GitHub, Neovim warns once and still starts with all options and keymaps.

| Key (leader = Space) | |
|---|---|
| `<leader>sf` / `<leader>sg` / `<leader>sw` | find files / grep (needs `rg`) / grep word under cursor |
| `<leader><leader>` | open buffers |
| `<leader>w` | save |
| `]c` / `[c`, `<leader>hp`, `<leader>hb` | next/prev git hunk, preview hunk, blame line |
| `:Git` | fugitive |
| `Esc Esc` (terminal) | leave terminal mode |

## Installing the tools without sudo

All four are on conda-forge (checked: stow 2.4.1, git 2.56.1, nvim 0.12.7, tmux 3.8).
If the server has no conda, install [Miniforge](https://github.com/conda-forge/miniforge) into your home first; its installer needs no root.

```bash
conda create -n tools --override-channels -c conda-forge stow git nvim tmux
mkdir -p ~/.local/bin
for t in stow git nvim tmux; do ln -sf "$(conda info --base)/envs/tools/bin/$t" ~/.local/bin/$t; done
```
`rc.sh` puts `~/.local/bin` first in PATH, so these work in every shell without `conda activate`.
A conda tmux 3.8 also means you don't need the tmux older than 3.1 workaround.
If a tmux server from the system tmux is still running, stop it (`tmux kill-server`) before you start the new one: client and server should be the same version.

Neovim only, without conda (needs a reasonably recent glibc; if it fails with `GLIBC_2.xx not found`, use conda):
```bash
curl -fL https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz | tar xz -C ~
mkdir -p ~/.local/bin && ln -s ~/nvim-linux-x86_64/bin/nvim ~/.local/bin/nvim
```

## Shared-server notes
- No secrets in this repo, and none should be added: it's public.
- Prefer SSH agent forwarding (`ssh -A`) or a passphrase-protected key over leaving unprotected private keys on a shared machine.

## Tests

```bash
bash tests/run.sh       # syntax, shellcheck, configs parse, stow vs fallback links identical,
                        # conflicts, tmux version detection, install/uninstall round trip, Neovim plugins
bash tests/docker.sh    # the same on ubuntu 18.04 / 20.04 / 24.04 and rocky 8 (needs Docker)
```
The suite works on a copy of the repo and checks that your working tree is unchanged afterwards. CI runs both on every push and pull request.

## License
MIT
