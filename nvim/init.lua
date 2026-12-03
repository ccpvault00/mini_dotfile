-- mini_dotfile: lean Neovim config for shared servers (Neovim >= 0.10).
-- No LSP / Mason / treesitter: they need node, compilers and network that shared servers often lack.
-- If plugins cannot be downloaded (no git or no internet) the options and keymaps below still apply.

vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

-- [[ Options ]]
vim.o.number = true
vim.o.mouse = 'a'
vim.o.showmode = false
vim.o.breakindent = true
vim.o.undofile = true
vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.signcolumn = 'yes'
vim.o.updatetime = 250
vim.o.timeoutlen = 300
vim.o.splitright = true
vim.o.splitbelow = true
vim.o.list = true
vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
vim.o.inccommand = 'split'
vim.o.cursorline = true
vim.o.scrolloff = 10
vim.o.confirm = true
vim.o.autoread = true
vim.o.termguicolors = true

-- [[ Clipboard ]]
-- Over SSH there is no X clipboard: copy through the terminal with OSC 52 (lands on your laptop).
-- Paste reads Neovim's own register, because many terminals refuse OSC 52 reads (and would hang).
if os.getenv 'SSH_TTY' and vim.ui.clipboard and vim.ui.clipboard.osc52 then
  local osc52 = require 'vim.ui.clipboard.osc52'
  local function paste() return { vim.fn.split(vim.fn.getreg '', '\n'), vim.fn.getregtype '' } end
  vim.g.clipboard = {
    name = 'OSC 52',
    copy = { ['+'] = osc52.copy '+', ['*'] = osc52.copy '*' },
    paste = { ['+'] = paste, ['*'] = paste },
  }
end
vim.schedule(function() vim.o.clipboard = 'unnamedplus' end)

-- [[ Keymaps ]]
local map = vim.keymap.set
map('n', '<Esc>', '<cmd>nohlsearch<CR>')
map('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })
map('n', '<leader>q', vim.diagnostic.setloclist, { desc = 'Diagnostic [Q]uickfix list' })
map('n', '<leader>w', '<cmd>write<CR>', { desc = '[W]rite file' })
-- Window moves (vim-tmux-navigator below extends these across tmux panes).
map('n', '<C-h>', '<C-w><C-h>', { desc = 'Focus left window' })
map('n', '<C-l>', '<C-w><C-l>', { desc = 'Focus right window' })
map('n', '<C-j>', '<C-w><C-j>', { desc = 'Focus lower window' })
map('n', '<C-k>', '<C-w><C-k>', { desc = 'Focus upper window' })
map('t', '<C-h>', '<C-\\><C-n><C-w>h')
map('t', '<C-l>', '<C-\\><C-n><C-w>l')
map('t', '<C-j>', '<C-\\><C-n><C-w>j')
map('t', '<C-k>', '<C-\\><C-n><C-w>k')
-- Keep the selection when indenting in visual mode.
map('v', '<', '<gv')
map('v', '>', '>gv')

-- [[ Autocommands ]]
local aug = vim.api.nvim_create_augroup('mini-dotfile', { clear = true })
vim.api.nvim_create_autocmd('TextYankPost', {
  group = aug,
  desc = 'Highlight yanked text',
  callback = function() (vim.hl or vim.highlight).on_yank() end,
})
vim.api.nvim_create_autocmd({ 'FocusGained', 'BufEnter', 'CursorHold' }, {
  group = aug,
  desc = 'Reload files changed on disk (e.g. by a job writing results)',
  callback = function()
    if vim.fn.mode() ~= 'c' and vim.fn.getcmdwintype() == '' then vim.cmd 'checktime' end
  end,
})
vim.api.nvim_create_autocmd('BufReadPost', {
  group = aug,
  desc = 'Return to the last cursor position',
  callback = function(args)
    local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
    if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(args.buf) then pcall(vim.api.nvim_win_set_cursor, 0, mark) end
  end,
})

-- [[ Plugins (lazy.nvim) ]]
local lazypath = vim.fn.stdpath 'data' .. '/lazy/lazy.nvim'
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local out = vim.fn.system { 'git', 'clone', '--filter=blob:none', '--branch=stable', 'https://github.com/folke/lazy.nvim.git', lazypath }
  if vim.v.shell_error ~= 0 then
    vim.notify('mini_dotfile: could not download lazy.nvim, running without plugins.\n' .. out, vim.log.levels.WARN)
    return
  end
end
vim.opt.rtp:prepend(lazypath)

require('lazy').setup({
  { 'folke/tokyonight.nvim', priority = 1000, config = function() vim.cmd.colorscheme 'tokyonight-night' end },
  'christoomey/vim-tmux-navigator', -- Ctrl+h/j/k/l across Neovim splits and tmux panes
  'tpope/vim-fugitive', -- :Git
  { 'NMAC427/guess-indent.nvim', opts = {} },
  {
    'lewis6991/gitsigns.nvim',
    opts = {
      on_attach = function(buf)
        local gs = require 'gitsigns'
        map('n', ']c', function() gs.nav_hunk 'next' end, { buffer = buf, desc = 'Next git hunk' })
        map('n', '[c', function() gs.nav_hunk 'prev' end, { buffer = buf, desc = 'Previous git hunk' })
        map('n', '<leader>hp', gs.preview_hunk, { buffer = buf, desc = 'Git [H]unk [P]review' })
        map('n', '<leader>hb', gs.blame_line, { buffer = buf, desc = 'Git [H]unk [B]lame line' })
      end,
    },
  },
  { 'folke/which-key.nvim', event = 'VimEnter', opts = { delay = 300 } },
  {
    'nvim-telescope/telescope.nvim',
    dependencies = { 'nvim-lua/plenary.nvim' },
    config = function()
      local tb = require 'telescope.builtin'
      map('n', '<leader>sf', tb.find_files, { desc = '[S]earch [F]iles' })
      map('n', '<leader>sg', tb.live_grep, { desc = '[S]earch by [G]rep (needs ripgrep)' })
      map('n', '<leader>sw', tb.grep_string, { desc = '[S]earch current [W]ord' })
      map('n', '<leader>sh', tb.help_tags, { desc = '[S]earch [H]elp' })
      map('n', '<leader>sr', tb.resume, { desc = '[S]earch [R]esume' })
      map('n', '<leader><leader>', tb.buffers, { desc = 'Find open buffers' })
      map('n', '<leader>/', tb.current_buffer_fuzzy_find, { desc = 'Fuzzy search in buffer' })
    end,
  },
  {
    'nvim-mini/mini.nvim',
    config = function()
      require('mini.ai').setup()
      require('mini.surround').setup()
      require('mini.statusline').setup { use_icons = false }
    end,
  },
}, {
  -- Lockfile outside the repo: plugin updates on a server must not leave your clone dirty.
  lockfile = vim.fn.stdpath 'data' .. '/lazy-lock.json',
  install = { colorscheme = { 'tokyonight', 'habamax' } },
  ui = { icons = vim.g.have_nerd_font and {} or { cmd = '⌘', config = '🛠', event = '📅', ft = '📂', init = '⚙', keys = '🗝', plugin = '🔌', runtime = '💻', require = '🌙', source = '📄', start = '🚀', task = '📌', lazy = '💤 ' } },
  change_detection = { notify = false },
})
