-- Installs this plugin with lazy.nvim and with vim.pack into an empty Neovim: nvim -l test/install.lua
-- Checks that nothing loads before Insert mode and that it attaches by itself after that.
local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')
local nvim = vim.env.CIP_NVIM or vim.v.progpath
local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, 'p')

---The plugin as a user gets it: a git repository with the files of the working tree.
local function repo_of(name, from, folders)
  local dir = tmp .. '/' .. name
  vim.fn.mkdir(dir)
  for _, cmd in ipairs({
    vim.list_extend(vim.list_extend({ 'cp', '-R' }, folders), { dir }),
    { 'git', '-C', dir, 'init', '-q', '-b', 'main' },
    { 'git', '-C', dir, 'add', '.' },
    { 'git', '-C', dir, '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'test' },
  }) do
    local result = vim.system(cmd, { cwd = from }):wait()
    assert(result.code == 0, result.stderr)
  end
  return dir
end
local repo = repo_of('cmp-image-preview.nvim', root, { 'lua', 'plugin', 'doc' })
local snacks = repo_of('snacks.nvim', root .. '/.deps/snacks.nvim', { 'lua', 'plugin' })

local checks = [[
  local function fail(m) io.stdout:write('FAIL ' .. m .. '\n') vim.cmd('cquit') end
  local ok, err = pcall(function()
    assert(not package.loaded['cmp-image-preview'] and not package.loaded['snacks.image'], 'loaded before Insert mode')
    vim.api.nvim_feedkeys(vim.keycode('i<Esc>'), 'tx', false)
    vim.wait(3000, function() return package.loaded['cmp-image-preview.renderer'] ~= nil end, 20)
    assert(package.loaded['cmp-image-preview.renderer'], 'not loaded on InsertEnter')
    local events = vim.api.nvim_get_autocmds({ group = 'cmp-image-preview.pum', event = 'CompleteChanged' })
    assert(#events == 1, 'not attached')
    assert(#vim.api.nvim_get_autocmds({ event = 'BufReadCmd', pattern = '*.png' }) == 0, 'image buffers taken over')
    vim.cmd('checkhealth cmp-image-preview')
    local text -- the report is written in the background since 0.13
    vim.wait(5000, function()
      text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
      return text:find('built%-in menu') ~= nil
    end, 50)
    assert(text:find('snacks.nvim is installed') and text:find('built%-in menu[^\n]*attached'), 'checkhealth: ' .. text)
    vim.cmd('help cmp-image-preview')
  end)
  if not ok then fail(err) end
  vim.cmd('qa!')
]]
local inits = {
  ['lazy.nvim'] = ([[
    vim.opt.rtp:prepend(%q)
    require('lazy').setup({
      { url = 'file://' .. %q, name = 'cmp-image-preview.nvim', event = { 'InsertEnter', 'CmdlineEnter' },
        opts = {}, dependencies = { { dir = %q, name = 'snacks.nvim' } } },
    }, { rocks = { enabled = false }, change_detection = { enabled = false } })
  ]]):format(root .. '/.deps/lazy.nvim', repo, snacks),
  ['vim.pack'] = ([[
    vim.pack.add({ { src = 'file://' .. %q, name = 'snacks.nvim' }, 'file://' .. %q }, { confirm = false })
  ]]):format(snacks, repo),
}

---Neovim without anything inherited from the one that runs this test.
local function run(args, env)
  return vim
    .system(vim.list_extend({ 'env', '-u', 'VIMRUNTIME', '-u', 'VIM', nvim, '--headless' }, args), {
      env = env,
      timeout = 60000,
    })
    :wait()
end

local has_pack = run({ '--clean', '-c', 'exe has("nvim-0.12") ? "qa" : "cq"' }).code == 0
local failed = false
for name, init in vim.spairs(inits) do
  if name == 'vim.pack' and not has_pack then
    io.write('skip vim.pack: needs Neovim 0.12\n')
  else
    local dir = tmp .. '/' .. name
    vim.fn.mkdir(dir)
    vim.fn.writefile(vim.split(init, '\n'), dir .. '/init.lua')
    vim.fn.writefile(vim.split(checks, '\n'), dir .. '/checks.lua')
    local result = run({ '-u', dir .. '/init.lua', '-c', 'luafile ' .. dir .. '/checks.lua' }, {
      XDG_DATA_HOME = dir,
      XDG_STATE_HOME = dir,
      XDG_CACHE_HOME = dir,
      XDG_CONFIG_HOME = dir,
      NVIM_APPNAME = 'cip',
    })
    if result.code == 0 then
      io.write('ok   ' .. name .. '\n')
    else
      failed = true
      io.write('FAIL ' .. name .. '\n' .. result.stdout .. result.stderr .. '\n')
    end
  end
end
vim.fn.delete(tmp, 'rf')
os.exit(failed and 1 or 0)
