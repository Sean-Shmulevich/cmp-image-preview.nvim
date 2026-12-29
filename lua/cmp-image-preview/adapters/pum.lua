---Neovim's built-in menu: |ins-completion|, |vim.lsp.completion|, mini.completion and coq_nvim.
---It has no hook for drawing, so the image gets a window of its own beside the menu, and the
---documentation window is hidden meanwhile.
local path = require('cmp-image-preview.path')
local renderer = require('cmp-image-preview.renderer')

---@type cmp-image-preview.Adapter
local M = {} ---@diagnostic disable-line: missing-fields

local attached = false
local buf ---@type integer?
local win ---@type integer?
local active = false -- an image is shown or loading
local hiding = false -- documentation windows stay hidden
local hidden = {} ---@type integer[]

---@param id integer
---@return boolean
local function is_docs(id)
  return id == vim.fn.complete_info({ 'preview_winid' }).preview_winid
    or vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(id)):find('^minicompletion://%d+/item%-info$') ~= nil
    or tostring(vim.w[id]['coq.float']):find('preview') ~= nil
end

local function hide_docs()
  if not hiding then
    return
  end
  for _, id in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if is_docs(id) and not vim.api.nvim_win_get_config(id).hide then
      vim.api.nvim_win_set_config(id, { hide = true })
      table.insert(hidden, id)
    end
  end
end

---@param loading? boolean keep a pending image
local function close(loading)
  if not active then
    return
  end
  active, hiding = loading == true, false
  if not loading then
    renderer.clear()
  end
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_close(win, true)
  end
  win = nil
  for _, id in ipairs(hidden) do
    if vim.api.nvim_win_is_valid(id) then
      vim.api.nvim_win_set_config(id, { hide = false })
    end
  end
  hidden = {}
end

---@param border string|string[]
---@return integer cells taken in each direction
local function frame_size(border)
  return (border == 'none' or border == '') and 0 or border == 'shadow' and 1 or 2
end

---The side of the menu where the image gets larger, level with the menu and off the cursor line.
---@param img table
---@return vim.api.keyset.win_config?, cmp-image-preview.Size?
local function layout(img)
  local pum = vim.fn.pum_getpos()
  if not pum.row then
    return
  end
  local config = require('cmp-image-preview').config
  local border = config.border or (vim.o.winborder ~= '' and vim.o.winborder or 'single')
  local frame = frame_size(border)
  local pum_frame = vim.fn.exists('+pumborder') == 1 and frame_size(vim.o.pumborder) or 0
  local above = pum.row < vim.fn.screenrow() - 1
  local bottom = above and pum.row + pum.height + pum_frame or vim.o.lines - vim.o.cmdheight
  local max_height = math.min(config.max_height, bottom - (above and 0 or pum.row) - frame)
  local left_end = pum.col - 1
  local right_start = pum.col + pum.width + math.max(pum_frame, pum.scrollbar and 1 or 0)

  local left = renderer.fit(img, math.min(config.max_width, left_end - frame), max_height)
  local right = renderer.fit(img, math.min(config.max_width, vim.o.columns - right_start - frame), max_height)
  local use_left = left and (not right or left.width * left.height > right.width * right.height)
  local size = use_left and left or right
  if not size then
    return
  end
  local win_config = {
    relative = 'editor',
    row = above and bottom - size.height - frame or pum.row,
    col = use_left and left_end - size.width - frame or right_start,
    width = size.width,
    height = size.height,
    border = border,
    style = 'minimal',
    focusable = false,
    zindex = 101, -- just above the menu
  }
  return win_config, size
end

---@param file string
---@param img table
---@return boolean
local function show(file, img)
  local win_config, size = layout(img)
  if not win_config or not size then
    return false
  end
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].filetype = 'cmp-image-preview'
  end
  renderer.draw(buf, file, size)
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_set_config(win, win_config)
  else
    win_config.noautocmd = true
    win = vim.api.nvim_open_win(buf, false, win_config)
    vim.wo[win].wrap = false
    vim.wo[win].winblend = 0 -- blending changes the colour that holds the image id
  end
  hiding = true
  hide_docs()
  return true
end

---@param item table entry of |complete-items|
local function preview(item)
  local file = renderer.supported() and path.from_item(item)
  local cmp = package.loaded['cmp'] -- its native view uses this menu too, but has its own adapter
  if not file or vim.fn.pumvisible() == 0 or (cmp and cmp.visible()) then
    return close()
  end
  active, hiding = true, true
  hide_docs()
  renderer.preview(file, {
    show = function(img)
      return show(file, img)
    end,
    blank = function()
      if buf and win and vim.api.nvim_win_is_valid(win) then
        renderer.blank(buf)
      end
      return true
    end,
    text = close,
  })
end

function M.refresh()
  if vim.fn.pumvisible() == 1 then
    local info = vim.fn.complete_info({ 'items', 'selected' })
    preview(info.items[info.selected + 1] or {})
  end
end

function M.attach()
  if attached then
    return true
  end
  attached = true

  -- Windows are locked during completion events, and some menus close and reopen on every key:
  -- wait, and follow only the last event.
  local latest = 0
  local function follow(callback)
    latest = latest + 1
    local mine = latest
    vim.schedule(function()
      if mine == latest then
        callback()
      end
    end)
  end

  local group = vim.api.nvim_create_augroup('cmp-image-preview.pum', {})
  vim.api.nvim_create_autocmd('CompleteChanged', {
    group = group,
    callback = function()
      local item = vim.v.event.completed_item or {}
      follow(function()
        preview(item)
      end)
    end,
  })
  vim.api.nvim_create_autocmd({ 'CompleteDone', 'InsertLeave' }, {
    group = group,
    callback = function()
      follow(close)
    end,
  })
  vim.api.nvim_create_autocmd('VimResized', { group = group, callback = vim.schedule_wrap(M.refresh) })
  vim.api.nvim_create_autocmd('WinNew', { group = group, callback = vim.schedule_wrap(hide_docs) })
  vim.api.nvim_create_autocmd('User', {
    group = group,
    pattern = { 'MiniCompletionWindowOpen', 'MiniCompletionWindowUpdate' },
    callback = hide_docs,
  })
  return true
end

return M
