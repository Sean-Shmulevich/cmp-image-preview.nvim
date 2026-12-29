---Draws images with snacks.nvim, as text cells (Kitty unicode placeholders) in the popup's own
---buffer: they move, clip and close with the popup. No other file knows the image library.
local M = {}

---@class cmp-image-preview.Size
---@field width integer
---@field height integer

---@class cmp-image-preview.Shown: cmp-image-preview.Size
---@field buf integer
---@field path string
---@field placement table

---@class cmp-image-preview.Handlers
---@field show fun(img: table): boolean draw the loaded image; false if it does not fit
---@field blank fun(): boolean empty the popup while loading; false if it is not open
---@field text fun(loading: boolean) show the menu's own text; the image may still come if loading

local PATIENCE = 150 -- ms the popup stays blank before it shows the menu's own text

M.current = nil ---@type cmp-image-preview.Shown?

local supported ---@type boolean?
local request = 0 -- number of the latest load; older ones are dropped
local stamps = {} ---@type table<string, string> path -> time and size when last loaded

---@return boolean
function M.supported()
  return supported == true
end

---Ask the terminal once, in the background, whether it can show images.
---@param on_supported? fun()
function M.detect(on_supported)
  if supported ~= nil then
    return
  end
  supported = false
  local ok, snacks = pcall(require, 'snacks')
  if not ok then
    return
  end
  local config, terminal = snacks.image.config, snacks.image.terminal
  if not config.enabled then
    -- Placing an image runs this setup, which would take over opening image files. Whether snacks
    -- shows images in files and documents is up to the user, so run it first, without file types.
    local formats = config.formats
    config.formats = {}
    snacks.image.setup()
    config.formats = formats
  end
  terminal.detect(function(term)
    local version = term.terminal == 'iTerm2' and vim.version.parse(term.version or '')
    if version and vim.version.ge(version, '3.7.10') then
      -- snacks does not know that iTerm2 can do this. First in the list, so tmux settings still win.
      table.insert(terminal.envs(), 1, { name = 'iterm2', terminal = 'iterm2', supported = true, placeholders = true })
      terminal._env = nil
    end
    local env = terminal.env()
    supported = env.supported == true and env.placeholders == true
    if supported and on_supported then
      on_supported()
    end
  end)
end

local function remove()
  if M.current then
    pcall(M.current.placement.close, M.current.placement)
    M.current = nil
  end
end

---Remove the image and forget a pending one.
function M.clear()
  request = request + 1
  remove()
end

---@param buf integer
---@param lines string[]
local function fill(buf, lines)
  local modifiable = vim.bo[buf].modifiable
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_clear_namespace(buf, -1, 0, -1)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = modifiable
  vim.bo[buf].modified = false
end

---Empty the buffer but keep its size, and any pending image.
---@param buf integer
function M.blank(buf)
  remove()
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  fill(
    buf,
    vim.tbl_map(function(line)
      return (' '):rep(vim.api.nvim_strwidth(line))
    end, lines)
  )
end

---snacks caches conversions by path alone: drop them when the file has changed.
---@param path string
local function drop_stale(path)
  local stat = assert(vim.uv.fs_stat(path))
  local stamp = ('%d.%d.%d'):format(stat.mtime.sec, stat.mtime.nsec, stat.size)
  if stamps[path] == stamp then
    return
  end
  local image, changed = require('snacks').image, stamps[path] ~= nil
  for _, step in ipairs(image.convert.convert({ src = path }).steps) do
    local cached = step.file ~= path and vim.uv.fs_stat(step.file)
    if cached and (changed or cached.mtime.sec < stat.mtime.sec) then
      os.remove(step.file)
    end
  end
  if changed then
    image.image.clear()
  end
  stamps[path] = stamp
end

---Calls back at once if the image is already loaded, and never if another request comes first.
---@param path string
---@param callback fun(img?: table) nil if it cannot be read
local function load(path, callback)
  request = request + 1
  local mine = request
  local ok, img = pcall(function()
    drop_stale(path)
    return require('snacks').image.image.new(path)
  end)
  local function poll()
    if mine ~= request then
      return
    elseif not ok or img:failed() then
      callback(nil)
    elseif img:ready() and img.sent then
      callback(img)
    else
      vim.defer_fn(poll, 10)
    end
  end
  poll()
end

---Load an image and show it. Until then the popup is blank for a moment, then has the menu's text.
---@param path string
---@param on cmp-image-preview.Handlers
function M.preview(path, on)
  local done = false
  load(path, function(img)
    done = true
    if not (img and on.show(img)) then
      M.clear()
      on.text(false)
    end
  end)
  if done then
    return
  elseif not on.blank() then
    return on.text(true)
  end
  local mine = request
  vim.defer_fn(function()
    if not done and mine == request then
      on.text(true)
    end
  end, PATIENCE)
end

---The size in cells that hugs the image, near its natural size or scaled down to the limits.
---Terminals keep the aspect ratio, so rounding both sides on their own leaves a gap at small
---images. This takes the whole-cell size with the least empty space instead.
---@param img table
---@param max_width integer
---@param max_height integer
---@return cmp-image-preview.Size?
function M.fit(img, max_width, max_height)
  local px = img.info and img.info.size
  if max_width < 1 or max_height < 1 or not px or px.width < 1 or px.height < 1 then
    return
  end
  local cell = require('snacks').image.terminal.size()
  local width = px.width * cell.scale / cell.cell_width
  local height = px.height * cell.scale / cell.cell_height
  local scale = math.min(1, max_width / width, max_height / height)
  width, height = width * scale, height * scale

  local best, best_score ---@type cmp-image-preview.Size?, number?
  local function try(w, h)
    w = math.min(max_width, math.max(1, w))
    h = math.min(max_height, math.max(1, h))
    local zoom = math.min(w / width, h / height)
    local empty = 1 - (width * zoom * height * zoom) / (w * h)
    local score = empty + 0.25 * math.abs(math.log(zoom))
    if not best_score or score < best_score then
      best, best_score = { width = w, height = h }, score
    end
  end
  for extra = 0, 1 do
    local w, h = math.floor(width) + extra, math.floor(height) + extra
    try(w, math.floor(math.max(w, 1) * height / width + 0.5))
    try(math.floor(math.max(h, 1) * width / height + 0.5), h)
  end
  return best
end

---Fill the buffer with blanks of the image's size and lay the image over them, so that the menu
---sizes and places its popup as it does for text.
---@param buf integer
---@param path string
---@param size cmp-image-preview.Size
function M.draw(buf, path, size)
  local width, height, shown = size.width, size.height, M.current
  if shown and shown.buf == buf and shown.path == path and shown.width == width and shown.height == height then
    return
  end
  M.clear()
  fill(buf, vim.fn['repeat']({ (' '):rep(width) }, height))
  local placement = require('snacks').image.placement.new(buf, path, {
    inline = true,
    conceal = true,
    pos = { 1, 0 },
    range = { 1, 0, height, 0 },
    width = width,
    height = height,
  })
  -- snacks is made for images in documents. Adapt this one placement to a popup:
  local class = getmetatable(placement).__index
  -- a narrow wrapping window changes the layout, but the popup only gets its size after drawing
  placement.wins = function()
    return {}
  end
  placement.is_concealed = function()
    return false
  end
  placement.state = function(self)
    local state = class.state(self)
    state.loc.width, state.loc.height = width, height -- not rounded again
    state.wins = { 0 } -- not hidden while the popup is still closed
    return state
  end
  -- one-row images are inline text, which would push the blanks aside instead of covering them
  placement._render = function(self, marks)
    for _, mark in ipairs(marks) do
      if mark.virt_text_pos == 'inline' then
        mark.virt_text_pos, mark.virt_text_win_col, mark.conceal = 'overlay', 0, nil
      end
    end
    return class._render(self, marks)
  end
  class.update(placement) -- now, not debounced: the popup never opens empty
  M.current = { buf = buf, path = path, width = width, height = height, placement = placement }
end

return M
