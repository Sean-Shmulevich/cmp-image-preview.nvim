-- Headless tests: nvim -l test/run.lua [ENGINE...]
-- Each engine runs in its own Neovim ($CIP_NVIM or this one) that is told it runs in Kitty.
-- They check sizes, places and the commands sent to the terminal, not the pixels it draws.
local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')
local fixtures = root .. '/.test/fixtures'
local nvim = vim.env.CIP_NVIM or vim.v.progpath
local made = vim.system({ 'sh', root .. '/test/fixtures.sh', fixtures }):wait()
assert(made.code == 0, made.stderr)

local failed, passed, times = 0, 0, {}
local function check(name, ok, detail)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    io.write(
      ('  FAIL %s: %s\n'):format(
        name,
        type(detail) == 'table' and vim.inspect(detail, { newline = ' ', indent = '' }) or tostring(detail)
      )
    )
  end
end

local Child = {}
Child.__index = Child

function Child.start(engine, env)
  local sock = vim.fn.tempname()
  local xdg = root .. '/.test/headless/' .. engine -- engines may be tested side by side
  local job = vim.fn.jobstart({
    'env',
    '-u',
    'TMUX',
    '-u',
    'VIMRUNTIME',
    '-u',
    'VIM',
    nvim,
    '--headless',
    '--listen',
    sock,
    '-u',
    root .. '/test/init.lua',
    'notes.md',
  }, {
    cwd = fixtures,
    env = vim.tbl_extend('force', {
      CIP_ENGINE = engine,
      CIP_RECORD = '1',
      SNACKS_KITTY = 'true',
      NVIM_APPNAME = 'cip-test',
      XDG_CONFIG_HOME = xdg,
      XDG_DATA_HOME = xdg,
      XDG_STATE_HOME = xdg,
      XDG_CACHE_HOME = xdg,
    }, env or {}),
  })
  local self = setmetatable({ engine = engine, job = job }, Child)
  vim.wait(5000, function()
    local ok, chan = pcall(vim.fn.sockconnect, 'pipe', sock, { rpc = true })
    self.chan = ok and chan > 0 and chan or nil
    return self.chan ~= nil
  end, 20)
  self:lua('vim.o.columns, vim.o.lines = 100, 30')
  vim.wait(engine == 'coq' and 1500 or 300)
  self:keys('i') -- support is detected in the background on the first InsertEnter
  vim.wait(3000, function()
    return self:state().supported or (env or {}).SNACKS_KITTY == 'false'
  end, 50)
  return self
end
function Child:lua(code, ...)
  return vim.rpcrequest(self.chan, 'nvim_exec_lua', code, { ... })
end
function Child:keys(k)
  vim.rpcrequest(self.chan, 'nvim_input', k)
end
function Child:state()
  return self:lua('return CipTest.state()')
end
function Child:stop()
  pcall(vim.fn.chanclose, self.chan)
  vim.fn.jobstop(self.job)
end

--- Type text one key at a time, as a person would.
function Child:type(text)
  for c in text:gmatch('.') do
    self:keys(c)
    vim.wait(30)
  end
end

function Child:reset(before)
  self:keys('<C-e><Esc>')
  vim.wait(60)
  self:lua('vim.api.nvim_buf_set_lines(0, 0, -1, false, {})')
  self:keys(before or 'i')
  vim.wait(60)
end

--- Wait for a state, and then make sure it stays.
function Child:expect(want, ms)
  local s
  vim.wait(ms or 5000, function()
    s = self:state()
    return want(s)
  end, 20)
  vim.wait(60)
  s = self:state()
  return want(s), s
end

--- Open the menu on a prefix and select the wanted file.
function Child:select(prefix, file, before)
  self:reset(before)
  self:type('./' .. prefix)
  if self.engine == 'native' then
    self:keys('<C-x><C-f>')
  end
  local s
  vim.wait(3000, function()
    s = self:state()
    return s.menu
  end, 20)
  for _ = 1, 40 do
    if self:state().selected == file then
      return true
    end
    self:keys('<C-n>')
    vim.wait(40)
  end
  return false, self:state()
end

local function shows(file)
  return function(s)
    return s.path == file
      and s.selected == file
      and s.images == 1
      and s.docs == 0
      and s.live == 1
      and s.box.width == s.width
      and s.box.height == s.height
      and s.box.rows == s.height
      and s.box.cols == s.width
      and s.inside == true
  end
end
local function no_image(s)
  return s.images == 0 and s.live == 0 and s.path == nil
end

local function run(engine)
  io.write(engine .. '\n')
  vim.fn.delete(root .. '/.test/headless/' .. engine, 'rf') -- start without converted images
  local c = Child.start(engine)

  for _, file in ipairs({
    'img02.png',
    'fmt_jpeg.jpg',
    'fmt_gif.gif',
    'fmt_gif_animated.gif',
    'fmt_webp.webp',
    'fmt_svg.svg',
    'fmt_heic.heic',
    'fmt_bmp.bmp',
    'fmt_tiff.tiff',
    'alpha.png',
    'huge.png',
    'wide.png',
    'tall.png',
  }) do
    if vim.uv.fs_stat(fixtures .. '/' .. file) then
      local found, at = c:select(file:sub(1, file:find('fmt') and 4 or 3), file)
      check(file .. ' in menu', found, at)
      check(file, c:expect(shows(file)))
    else
      io.write('  skip ' .. file .. ' (ImageMagick cannot write it here)\n')
    end
  end

  -- the box hugs small images: less than one cell of empty space beside the drawn image
  for file, px in pairs({
    ['px_1x1.png'] = { 1, 1 },
    ['tiny.png'] = { 16, 16 },
    ['px_17x9.png'] = { 17, 9 },
    ['px_33x15.png'] = { 33, 15 },
    ['px_7x50.png'] = { 7, 50 },
    ['px_100x20.png'] = { 100, 20 },
  }) do
    c:select(file:sub(1, 3), file)
    local ok, s = c:expect(shows(file))
    local drawn = ok and math.min(s.box.width * 9, s.box.height * 18 * px[1] / px[2])
    check(file .. ' box', ok and s.box.width * 9 - drawn < 9, s)
    if file == 'tiny.png' then
      check('16x16 is 2x1 cells', ok and s.box.width == 2 and s.box.height == 1, s)
    end
  end

  for _, file in ipairs({ 'bad_garbage.png', 'bad_empty.png', 'bad_cut.png', 'readme.txt' }) do
    c:select(file:sub(1, 3), file)
    check(file .. ' falls back', c:expect(no_image))
  end

  -- fast cycling over mixed formats, down and up
  c:select('fmt', 'fmt_bmp.bmp')
  local t0 = vim.uv.hrtime()
  for i = 1, 120 do
    c:keys(i % 60 < 35 and '<C-n>' or '<C-p>')
    vim.wait(5)
  end
  local s0
  local ok, s = c:expect(function(s)
    s0 = s0 or s
    return s.selected == nil and no_image(s) or shows(s.selected)(s)
  end)
  times[#times + 1] = ('%s: 120 moves in %d ms'):format(engine, (vim.uv.hrtime() - t0) / 1e6)
  check('cycling', ok, s)

  c:select('img', 'img03.png')
  c:expect(shows('img03.png'))
  c:keys('<C-e>')
  check(
    'closing the menu',
    c:expect(function(x)
      return no_image(x) and not x.menu
    end)
  )
  c:select('img', 'img03.png')
  c:expect(shows('img03.png'))
  c:keys('<Esc>')
  check(
    'leaving Insert mode',
    c:expect(function(x)
      return no_image(x) and not x.menu
    end)
  )

  for name, before in pairs({
    ['bottom edge'] = '26o<Esc>A',
    ['right edge'] = '80i <Esc>A',
    ['bottom right'] = '26o<Esc>80i <Esc>A',
  }) do
    check(name .. ' menu', c:select('img', 'img02.png', before))
    check(name, c:expect(shows('img02.png')))
  end

  -- resizing with the menu open: the image stays inside the screen, or goes away with the popup
  c:select('img', 'img02.png')
  c:expect(shows('img02.png'))
  c:lua('vim.o.columns, vim.o.lines = 60, 16')
  vim.wait(200)
  check(
    'resize',
    c:expect(function(x)
      return x.images == 0 or (x.images == 1 and x.inside and x.box.width == x.width and x.box.height == x.height)
    end)
  )
  c:lua('vim.o.columns, vim.o.lines = 100, 30')

  -- a file that changes on disk
  local zz = 'zz' .. engine -- engines may be tested side by side
  local copy = fixtures .. '/' .. zz .. '_changes.png'
  vim.uv.fs_copyfile(fixtures .. '/img01.png', copy)
  c:select(zz, zz .. '_changes.png')
  local _, first = c:expect(shows(zz .. '_changes.png'))
  vim.uv.fs_copyfile(fixtures .. '/img03.png', copy)
  c:select(zz, zz .. '_changes.png')
  check(
    'changed file',
    c:expect(function(x)
      return shows(zz .. '_changes.png')(x) and x.width ~= first.width
    end)
  )
  -- and one that is deleted while the menu lists it
  vim.uv.fs_copyfile(fixtures .. '/img03.png', fixtures .. '/' .. zz .. '_gone.png')
  c:select(zz, zz .. '_changes.png')
  c:expect(shows(zz .. '_changes.png'))
  os.remove(fixtures .. '/' .. zz .. '_gone.png')
  c:keys('<C-n>')
  check('deleted file', c:expect(no_image))
  os.remove(copy)

  local messages = c:state().messages
  -- nvim-cmp's own, on Neovim 0.13
  messages = vim.trim((messages:gsub('vim%.lsp%.util%.stylize_markdown is deprecated[^\n]*', '')))
  check('no messages', messages == '', messages)
  c:stop()

  -- slow to load the first time, on an empty cache
  if engine == 'cmp' then
    c = Child.start(engine, { CIP_BARE = '1' })
    c:select('img', 'img02.png')
    vim.fn.delete(root .. '/.test/headless/' .. engine .. '/cip-test/snacks', 'rf')
    c:select('hug', 'huge.png')
    check('slow image, item without documentation', c:expect(shows('huge.png')))
    c:stop()
  end

  -- snacks' own images in documents stay as the user has them: off by default, or on
  for _, enabled in ipairs({ false, true }) do
    c = Child.start(engine, { CIP_SNACKS_IMAGE = enabled and '1' or nil })
    local config =
      "local c = require('snacks').image.config return vim.inspect({ c.enabled, c.formats, c.doc.inline, c.doc.float })"
    local before = c:lua(config)
    c:select('img', 'img02.png')
    check('preview, snacks.image ' .. tostring(enabled), c:expect(shows('img02.png')))
    check('snacks config unchanged', c:lua(config) == before, before)
    local attached = c:lua([[
      local all = vim.api.nvim_get_autocmds({ event = { 'FileType', 'BufReadCmd' } })
      return vim.iter(all):any(function(a) return a.group_name == 'snacks.image' end)
    ]])
    check('snacks documents ' .. (enabled and 'on' or 'off'), attached == enabled, attached)
    if not enabled then
      c:keys('<Esc>')
      c:lua([[
        vim.api.nvim_buf_set_lines(0, 0, -1, false, { '![](img02.png)', '' })
        vim.bo.filetype = 'markdown'
      ]])
      vim.wait(300)
      local marks = c:lua([[
        return #vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_create_namespace('snacks.image'), 0, -1, {})
      ]])
      check('no image in the document', marks == 0, marks)
    end
    c:stop()
  end

  c = Child.start(engine, { SNACKS_KITTY = 'false' })
  c:select('img', 'img02.png')
  vim.wait(300)
  check(
    'no image support',
    c:expect(function(x)
      return no_image(x) and x.menu
    end)
  )
  c:stop()
end

local engines = #_G.arg > 0 and _G.arg or { 'cmp', 'blink', 'native', 'lsp', 'mini', 'coq' }
for _, engine in ipairs(engines) do
  local ok, err = xpcall(run, debug.traceback, engine)
  if not ok then
    failed = failed + 1
    io.write('  ERROR ' .. err .. '\n')
  end
end
io.write(table.concat(times, '\n') .. '\n')
io.write(
  ('%d passed, %d failed on %s\n'):format(passed, failed, vim.split(vim.fn.system({ nvim, '--version' }), '\n')[1])
)
os.exit(failed == 0 and 0 or 1)
