-- Isolated test config: never loads the user's config. Start it through test/run.sh or test/run.lua.
-- CIP_ENGINE: blink | cmp | native | lsp | mini | coq
local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')
local engine = vim.env.CIP_ENGINE or 'blink'
local deps = {
  blink = { 'blink.cmp' },
  cmp = { 'nvim-cmp', 'cmp-path' },
  mini = { 'mini.completion' },
  coq = { 'coq_nvim' },
}
if not vim.env.CIP_OFF then
  vim.opt.rtp:prepend(root)
end
for _, d in ipairs(vim.list_extend({ 'snacks.nvim' }, deps[engine] or {})) do
  vim.opt.rtp:append(root .. '/.deps/' .. d)
end
vim.o.termguicolors = true
vim.o.background = vim.env.CIP_BG or 'dark'
vim.o.swapfile = false
vim.o.shadafile = 'NONE'
vim.o.number = true
vim.o.laststatus = 2
vim.o.statusline = ' ' .. (vim.env.CIP_LABEL or engine)

if vim.env.CIP_SNACKS_IMAGE then
  require('snacks').setup({ image = { enabled = true } })
end

--- A language server inside Neovim that offers the files of the working directory by bare name.
local function files_server()
  return {
    name = 'files',
    root_dir = vim.uv.cwd(),
    cmd = function()
      local closing = false
      return {
        request = function(method, _, reply)
          local result
          if method == 'initialize' then
            result = { capabilities = { completionProvider = { triggerCharacters = { '/' } } } }
          elseif method == 'textDocument/completion' then
            result = {}
            for name in vim.fs.dir('.') do
              result[#result + 1] = { label = name, kind = 17, detail = 'file' }
            end
            table.sort(result, function(a, b)
              return a.label < b.label
            end)
          end
          vim.schedule(function()
            reply(nil, result)
          end)
          return true, 1
        end,
        notify = function()
          return true
        end,
        is_closing = function()
          return closing
        end,
        terminate = function()
          closing = true
        end,
      }
    end,
  }
end

if engine == 'cmp' then
  local cmp = require('cmp')
  cmp.register_source('path', require('cmp_path').new()) -- its after/plugin file is not on the path
  cmp.setup({
    window = {
      completion = cmp.config.window.bordered({ border = 'single' }),
      documentation = cmp.config.window.bordered({ border = 'single' }),
    },
    mapping = {
      ['<C-n>'] = cmp.mapping.select_next_item({ behavior = 'select' }),
      ['<C-p>'] = cmp.mapping.select_prev_item({ behavior = 'select' }),
      ['<C-e>'] = cmp.mapping.abort(),
    },
    sources = { { name = vim.env.CIP_BARE and 'bare' or 'path' } },
  })
  -- items with a name and nothing else, as many language servers send
  cmp.register_source('bare', {
    get_trigger_characters = function()
      return { '/' }
    end,
    complete = function(_, _, reply)
      reply(vim
        .iter(vim.fs.dir('.'))
        :map(function(name)
          return { label = name }
        end)
        :totable())
    end,
  })
elseif engine == 'blink' then
  require('blink.cmp').setup({
    fuzzy = { implementation = 'lua' },
    sources = { default = { 'path' } },
    completion = {
      menu = { border = 'single' },
      list = { selection = { preselect = false, auto_insert = false } },
      documentation = {
        auto_show = true,
        auto_show_delay_ms = 0,
        update_delay_ms = 50,
        window = { border = 'single' },
      },
    },
  })
elseif engine == 'native' then
  vim.o.completeopt = 'menuone,noinsert,popup'
elseif engine == 'lsp' or engine == 'mini' then
  vim.o.completeopt = 'menuone,noinsert,popup'
  if engine == 'mini' then
    require('mini.completion').setup({ delay = { completion = 50, info = 50, signature = 50 } })
  end
  vim.api.nvim_create_autocmd('BufEnter', {
    callback = function(ev)
      if vim.bo[ev.buf].buftype ~= '' then
        return
      end
      vim.lsp.start(files_server())
    end,
  })
  if engine == 'lsp' then
    vim.api.nvim_create_autocmd('LspAttach', {
      callback = function(ev)
        vim.lsp.completion.enable(true, ev.data.client_id, ev.buf, { autotrigger = true })
      end,
    })
  end
elseif engine == 'coq' then
  -- the tmux source would offer text from other panes
  vim.g.coq_settings = { clients = { tmux = { enabled = false } } }
  vim.api.nvim_create_autocmd('VimEnter', {
    callback = function()
      require('coq').Now('-s')
    end,
  })
end

local M = { sent = {} }
_G.CipTest = M

--- What the terminal would hold, from the graphics commands sent so far.
if vim.env.CIP_RECORD then
  local terminal = require('snacks').image.terminal
  local request = terminal.request
  terminal.request = function(o)
    M.sent[#M.sent + 1] = { a = o.a, i = o.i, t = o.t }
    return request(o)
  end
end

local function selected()
  if engine == 'cmp' then
    local e = require('cmp').get_selected_entry()
    return e and e.completion_item.label
  elseif engine == 'blink' then
    local item = require('blink.cmp.completion.list').get_selected_item()
    return item and item.label
  end
  local info = vim.fn.complete_info({ 'selected', 'items' })
  local item = info.selected >= 0 and info.items[info.selected + 1]
  return item and vim.fs.basename(item.word)
end

function M.state()
  local renderer = require('cmp-image-preview.renderer')
  local shown = renderer.current or {}
  local s = { path = shown.path and vim.fs.basename(shown.path), width = shown.width, height = shown.height }
  s.supported = renderer.supported()
  s.selected = selected()
  s.menu = engine == 'cmp' and require('cmp').visible()
    or engine == 'blink' and require('blink.cmp').is_visible()
    or vim.fn.pumvisible() == 1
  s.cell = require('snacks').image.terminal.size()
  s.env = require('snacks').image.terminal.env().name
  s.size = { vim.o.columns, vim.o.lines }
  s.images, s.docs = 0, 0
  local ns = vim.api.nvim_create_namespace('snacks.image')
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local c = vim.api.nvim_win_get_config(win)
    if c.relative ~= '' and not c.hide then
      local buf = vim.api.nvim_win_get_buf(win)
      local rows, cols = 0, 0
      for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
        for _, chunk in ipairs(m[4].virt_text or {}) do
          if vim.fn.strgetchar(chunk[1], 0) == 0x10EEEE then
            rows, cols = rows + 1, vim.fn.strcharlen(chunk[1])
          end
        end
      end
      if rows > 0 then
        s.images = s.images + 1
        local pos = vim.api.nvim_win_get_position(win)
        local frame = c.border and c.border ~= 'none' and 2 or 0
        s.box = { row = pos[1], col = pos[2], width = c.width, height = c.height, rows = rows, cols = cols }
        s.inside = pos[1] >= 0
          and pos[2] >= 0
          and pos[1] + c.height + frame <= vim.o.lines
          and pos[2] + c.width + frame <= vim.o.columns
      elseif
        vim.tbl_contains({ 'cmp_docs', 'blink-cmp-documentation', 'cmp-image-preview' }, vim.bo[buf].filetype)
        or vim.api.nvim_buf_get_name(buf):find('item%-info$')
        or vim.w[win]['coq.float']
        or win == vim.fn.complete_info({ 'preview_winid' }).preview_winid
      then
        s.docs = s.docs + 1
        s.text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, 3, false), '|')
      end
    end
  end
  local live = {}
  for _, o in ipairs(M.sent) do
    if o.a == 'p' then
      live[o.i] = true
    elseif o.a == 'd' then
      live[o.i] = nil
    end
  end
  s.live = vim.tbl_count(live)
  s.messages = vim.trim(vim.fn.execute('messages'))
  return s
end

function _G.Cip()
  return vim.json.encode(M.state())
end
