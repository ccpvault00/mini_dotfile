-- mini_dotfile: lean Neovim config for shared servers (Neovim >= 0.10).
-- No LSP servers / Mason / nvim-treesitter: they need node, compilers and network that shared servers often lack.
-- R.nvim is the one plugin that compiles something; it loads only where R, make and gcc exist (conda's R brings its own).
-- jupynvim (notebooks) is the one plugin that downloads a program; it loads only on Neovim >= 0.11 with curl.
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

-- [[ R ]]
-- `r script.R` (alias in rc.sh) sets R_AUTO_START: open the script with an R console beside it.
local r_missing = {}
if vim.fn.has 'nvim-0.11.4' == 0 then table.insert(r_missing, 'Neovim >= 0.11.4') end
for _, exe in ipairs { 'R', 'make' } do
  if vim.fn.executable(exe) == 0 then table.insert(r_missing, exe) end
end
-- conda's R brings a compiler, but only under a long name (x86_64-conda-linux-gnu-cc) next to R.
local cc = vim.fn.exepath 'gcc'
if cc == '' then cc = vim.fn.glob(vim.fs.dirname(vim.fn.exepath 'R') .. '/*-conda-linux-gnu-cc', false, true)[1] or '' end
if cc == '' then table.insert(r_missing, 'gcc') end
local has_r = #r_missing == 0
if has_r and not vim.env.CC then vim.env.CC = cc end -- read by the builds of R.nvim's helper and the R parser below
if vim.env.R_AUTO_START == 'true' and not has_r then
  vim.schedule(function()
    vim.notify('No R console, missing: ' .. table.concat(r_missing, ', ') .. ' (activate the conda env that has R first?)', vim.log.levels.WARN, { timeout = 15000 })
  end)
end

-- [[ Notebooks ]]
-- jupynvim downloads one helper program (a static build, so an old glibc is fine). Its installer compares it with the
-- SHA256SUMS file of the same release; that catches a broken download, not a release that was replaced as a whole.
local has_nb = vim.fn.has 'nvim-0.11' == 1 and vim.fn.executable 'curl' == 1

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
    version = vim.fn.has 'nvim-0.12' == 0 and '*' or nil, -- its main branch needs Neovim 0.12; releases run on older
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
    branch = vim.fn.has 'nvim-0.11' == 0 and '0.1.x' or nil, -- newer releases refuse to start on Neovim 0.10
    dependencies = { 'nvim-lua/plenary.nvim', 'nvim-telescope/telescope-ui-select.nvim' },
    config = function()
      require('telescope').setup { extensions = { ['ui-select'] = { require('telescope.themes').get_dropdown() } } }
      require('telescope').load_extension 'ui-select'
      local tb = require 'telescope.builtin'
      map('n', '<leader>sf', tb.find_files, { desc = '[S]earch [F]iles' })
      map('n', '<leader>sg', tb.live_grep, { desc = '[S]earch by [G]rep (needs ripgrep)' })
      map('n', '<leader>sw', tb.grep_string, { desc = '[S]earch current [W]ord' })
      map('n', '<leader>sh', tb.help_tags, { desc = '[S]earch [H]elp' })
      map('n', '<leader>sr', tb.resume, { desc = '[S]earch [R]esume' })
      map('n', '<leader>sk', tb.keymaps, { desc = '[S]earch [K]eymaps' })
      map('n', '<leader>sc', tb.commands, { desc = '[S]earch [C]ommands' })
      map('n', '<leader>s.', tb.oldfiles, { desc = '[S]earch recent files' })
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
  { 'dlyongemallo/diffview-plus.nvim', version = '*', cmd = { 'DiffviewOpen', 'DiffviewFileHistory' } },
  { -- :CsvViewToggle: CSV/TSV as an aligned table, header row and first column stay visible
    'hat0uma/csvview.nvim',
    cmd = { 'CsvViewEnable', 'CsvViewDisable', 'CsvViewToggle' },
    opts = {
      view = { sticky_header = { enabled = true, separator = '─' }, sticky_columns = { enabled = true, count = 1 } },
      parser = { comments = { '#', '//' } },
      keymaps = {
        textobject_field_inner = { 'if', mode = { 'o', 'x' } },
        textobject_field_outer = { 'af', mode = { 'o', 'x' } },
        jump_next_field_end = { '<Tab>', mode = { 'n', 'v' } },
        jump_prev_field_end = { '<S-Tab>', mode = { 'n', 'v' } },
        jump_next_row = { '<Enter>', mode = { 'n', 'v' } },
        jump_prev_row = { '<S-Enter>', mode = { 'n', 'v' } },
      },
    },
  },
  { 'MeanderingProgrammer/render-markdown.nvim', ft = 'markdown', opts = {} }, -- uses Neovim's bundled markdown parser
  { 'folke/todo-comments.nvim', event = 'VimEnter', dependencies = { 'nvim-lua/plenary.nvim' }, opts = { signs = false } },
  { -- Only the snacks that need no external tool; bigfile switches off slow features in large files.
    -- Not `input`: its box cuts off long questions, such as R.nvim's first-run "Create it now? [y/n]".
    'folke/snacks.nvim',
    priority = 1000,
    lazy = false,
    opts = {
      bigfile = { enabled = true },
      quickfile = { enabled = true },
      indent = { enabled = true },
      notifier = { enabled = true },
    },
  },
  { -- Completion from paths, snippets and open buffers (and R objects through R.nvim); <C-y> accepts
    'saghen/blink.cmp',
    version = '1.*',
    event = 'VimEnter',
    opts = {
      sources = { default = { 'lsp', 'path', 'snippets', 'buffer' } },
      fuzzy = { implementation = 'lua' }, -- the default downloads a prebuilt binary
      signature = { enabled = true },
    },
  },
  { -- R syntax tree for R.nvim: compile the generated C directly, so neither node nor the tree-sitter CLI is needed
    'r-lib/tree-sitter-r',
    version = '*',
    cond = has_r,
    lazy = false,
    build = 'mkdir -p parser queries/r && cp queries/highlights.scm queries/r/'
      .. ' && ${CC:-gcc} -O2 -fPIC -shared -Isrc src/parser.c src/scanner.c -o parser/r.so',
  },
  { -- R console, object browser, send code with <Enter>. First start builds its R package `nvimcom`.
    'R-nvim/R.nvim',
    cond = has_r,
    lazy = false,
    dependencies = { 'r-lib/tree-sitter-r' },
    config = function()
      -- :q in the last file window also closes the R console and object browser; without this they keep Neovim open.
      vim.api.nvim_create_autocmd('QuitPre', {
        group = aug,
        callback = function()
          local function is_file(buf) return vim.bo[buf].buftype == '' or vim.bo[buf].buftype == 'acwrite' end
          local cur = vim.api.nvim_get_current_win()
          local buf = vim.api.nvim_win_get_buf(cur)
          if not is_file(buf) or vim.bo[buf].modified then return end
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            if win ~= cur and vim.api.nvim_win_get_config(win).relative == '' and is_file(vim.api.nvim_win_get_buf(win)) then return end
          end
          for _, b in ipairs(vim.api.nvim_list_bufs()) do
            if vim.bo[b].buftype == 'terminal' or vim.bo[b].syntax == 'rbrowser' then vim.api.nvim_buf_delete(b, { force = true }) end
          end
        end,
      })
      local auto = vim.env.R_AUTO_START == 'true'
      require('r').setup {
        hook = {
          on_filetype = function()
            map('n', '<Enter>', '<Plug>RDSendLine', { buffer = true, desc = 'R: send line' })
            map('v', '<Enter>', '<Plug>RSendSelection', { buffer = true, desc = 'R: send selection' })
          end,
          -- Plots: where the R package httpgd is installed, start it. It serves the plots on 127.0.0.1 behind a random
          -- token and prints the URL; `ssh -L` brings the port to a browser. The port is fixed per user so one forward keeps
          -- working, but httpgd kills R when its port is taken, so the port is tried here first (0 = any free one).
          after_R_start = function()
            local port, s = 40000 + vim.uv.os_get_passwd().uid % 20000, vim.uv.new_tcp()
            local free = s:bind('127.0.0.1', port) == 0 and s:listen(1, function() end) == 0
            s:close()
            local r = 'if (requireNamespace("httpgd", quietly = TRUE) && !"unigd" %%in%% names(dev.list())) httpgd::hgd(port = %d)'
            vim.schedule(function() require('r.send').cmd(r:format(free and port or 0)) end)
            -- A forward to the usual port would hand the token in the URL to whoever holds that port.
            if not free then vim.notify(('Plots: port %d is taken by another program; forward the port in the URL R prints, not %d.'):format(port, port), vim.log.levels.WARN) end
          end,
        },
        R_args = { '--quiet', '--no-save' },
        rconsole_width = 80,
        min_editor_width = 60,
        objbr_place = 'console,below',
        objbr_h = 15,
        objbr_w = 40,
        objbr_mappings = {
          c = 'class',
          s = 'str({object})',
          ['<localleader>gg'] = 'head({object}, n = 15)',
          v = function() require('r.browser').toggle_view() end,
        },
        disable_cmds = { 'RClearConsole', 'RCustomStart', 'RSPlot', 'RSaveClose' },
        auto_start = auto and 'on startup' or 'no',
        objbr_auto_start = auto,
      }
    end,
  },
  { -- x.ipynb opens as a notebook: cells, kernels, outputs. Running a cell needs a kernel (ipykernel, IRkernel) in the active env.
    'sheng-tse/jupynvim',
    version = '*',
    cond = has_nb,
    event = { 'BufReadCmd *.ipynb', 'BufNewFile *.ipynb' },
    cmd = 'JupynvimOpen',
    build = function(plugin) loadfile(plugin.dir .. '/lua/jupynvim/install.lua')().run(plugin) end,
    config = function()
      -- The helper writes each kernel's connection file (ports and signing key) under $TMPDIR with default permissions.
      -- /tmp on a shared server is open to every user, so point it at a directory only this user can enter.
      local tmp = vim.fn.stdpath 'state' .. '/jupynvim-tmp'
      vim.fn.mkdir(tmp, 'p')
      vim.uv.fs_chmod(tmp, 448) -- 0700
      vim.env.TMPDIR = tmp
      -- auto_venv would run `.venv/bin/python` found beside the notebook (or up to 10 folders above) just by opening it;
      -- in someone else's folder that is their program. Kernels come from the active env or registered kernelspecs.
      local jn = require 'jupynvim'
      jn.setup { auto_venv = false }
      -- jupynvim also starts a kernel as soon as a notebook opens, inside the notebook's folder: Python then imports from
      -- that folder, and the helper takes kernels from a .venv / venv / env there or up to 10 folders above. Opening a file
      -- should run nothing, so that automatic start is dropped; a kernel starts on <leader>ns, the kernel picker or restart.
      -- Even then it asks first where an env folder exists or where other users can change the folder tree (group write
      -- passes only for the user's own private group; an ACL is not seen by this check).
      local pw, told = vim.uv.os_get_passwd(), {}
      local function doubt(dir)
        for _ = 1, 11 do
          local st = vim.uv.fs_stat(dir)
          local group_ok = st and (bit.band(st.mode, 16) == 0 or (st.gid == pw.gid and pw.gid == pw.uid))
          if not st or (st.uid ~= pw.uid and st.uid ~= 0) or bit.band(st.mode, 2) ~= 0 or not group_ok then return 'other users can change ' .. dir end
          for _, env in ipairs { '.venv', 'venv', 'env' } do
            if vim.uv.fs_stat(dir .. '/' .. env) then return dir .. '/' .. env .. ' may bring its own kernel' end
          end
          local up = vim.fs.dirname(dir)
          if up == dir then break end
          dir = up
        end
      end
      local function guard(fn, is_start)
        return function(buf, name, ...)
          local b = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
          -- The start on open comes from a timer; a start the user asked for carries a kernel name or comes from a keymap.
          local asked = not is_start or name ~= nil or debug.traceback():find('jupynvim/notebook/keymaps', 1, true) ~= nil
          if not asked then
            if not told[b] then vim.notify('No kernel yet: opening a notebook starts nothing. <leader>ns starts one.', vim.log.levels.INFO) end
            told[b] = true
            return
          end
          local path = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ':p')
          local why = not path:match '^jupynvim://' and (doubt(vim.fs.dirname(path)) or doubt(vim.fs.dirname(vim.uv.fs_realpath(path) or path)))
          -- No yes is remembered: the folder is looked at again on every start, and every doubtful start asks.
          if why and vim.fn.confirm('Start a kernel? ' .. why .. ', and programs found there may run.', '&Yes\n&No', 2) ~= 1 then return end
          return fn(buf, name, ...)
        end
      end
      jn.start_kernel = guard(jn.start_kernel, true)
      jn.restart_kernel = guard(jn.restart_kernel, false)
    end,
  },
}, {
  -- Lockfile outside the repo: plugin updates on a server must not leave your clone dirty.
  lockfile = vim.fn.stdpath 'data' .. '/lazy-lock.json',
  install = { colorscheme = { 'tokyonight', 'habamax' } },
  ui = { icons = vim.g.have_nerd_font and {} or { cmd = '⌘', config = '🛠', event = '📅', ft = '📂', init = '⚙', keys = '🗝', plugin = '🔌', runtime = '💻', require = '🌙', source = '📄', start = '🚀', task = '📌', lazy = '💤 ' } },
  change_detection = { notify = false },
})
