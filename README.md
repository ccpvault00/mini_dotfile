# mini_dotfile

bash, git, tmux and Neovim add-ons for shared servers.

## Set up 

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


## Tools without sudo

```bash
conda create -n tools --override-channels -c conda-forge stow git nvim tmux
mkdir -p ~/.local/bin
for t in stow git nvim tmux; do ln -sf "$(conda info --base)/envs/tools/bin/$t" ~/.local/bin/$t; done
tmux kill-server   # if an old system tmux server is running
```

## Memo 

- **shell**: `ll la l .. ...`, `g gs gl gd`, `ta [name]` (attach/create tmux), `tl`, `tv x.tsv` / `cv x.csv` (aligned table, also from a pipe), `plots [folder]` (the folder's images in a browser: prints a loopback URL with a token, open it through `ssh -L`), `myps`, `gpus`, `du1`, `df`; vim → nvim; `r x.R` (nvim + R console; activate the conda env with R first); Ctrl+S no longer freezes
- **git**: `st co cb br cm cam amend ri undo unstage last lg nx sizes`; credentials cached 1 h in memory (never `credential.helper store`)
- **tmux**: prefix Ctrl+A, mouse, vi copy (`v`/`y`, OSC 52 to laptop clipboard), `prefix r` reload, Ctrl+H/J/K/L across panes and nvim splits, `prefix Ctrl+L` clear
- **nvim** (≥ 0.10, no LSP): leader Space; `sf` files, `sg` grep, `sw` word, `<leader><leader>` buffers, `w` save; `]c [c` hunks, `hp` preview, `hb` blame; `:Git`, `:DiffviewOpen`, `:CsvViewToggle`; `sk` keys, `sc` commands, `s.` recent; completion `Ctrl+Y` accepts; R (≥ 0.11.4, needs R make gcc): Enter sends line/selection; the first `r` only installs, so quit and run it again; plots: with the R package `httpgd` the console prints a URL, open it through `ssh -L`; `x.ipynb` opens as a notebook (≥ 0.11, needs curl once; a kernel such as ipykernel in the active env): `ns` start kernel (opening starts none), `nr` run cell, `nb` new cell, `nK` pick kernel

