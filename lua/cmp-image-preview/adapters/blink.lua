---blink.cmp, through its `completion.documentation.draw` option. A draw function from the user's
---config still draws all other items.
local path = require('cmp-image-preview.path')
local renderer = require('cmp-image-preview.renderer')

---@type cmp-image-preview.Adapter
local M = {} ---@diagnostic disable-line: missing-fields

local user_draw ---@type fun(opts: table)?
local min_width ---@type integer?
local shown ---@type { window: table, buf: integer, file: string, img: table, size: cmp-image-preview.Size }?

local function reposition()
  require('blink.cmp.completion.windows.documentation').update_position()
end

---blink places the popup after drawing. If it got less room than the image, shrink to that.
local function settle()
  local win = shown and shown.window:get_win()
  if not shown or not win or not renderer.current or renderer.current.buf ~= shown.buf then
    return
  end
  vim.wo[win].winblend = 0 -- blending changes the colour that holds the image id
  local width, height = vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win)
  if width < shown.size.width or height < shown.size.height then
    shown.size = renderer.fit(shown.img, width, height) or shown.size
    renderer.draw(shown.buf, shown.file, shown.size)
    reposition()
  end
end

---@param opts { item: table, window: table, default_implementation: fun() }
local function draw(opts)
  local window, config = opts.window, opts.window.config
  min_width = min_width or config.min_width

  local function text()
    config.min_width = min_width
    if user_draw then
      user_draw(opts)
    else
      opts.default_implementation()
    end
  end

  local file = renderer.supported() and path.from_item(opts.item)
  if not file then
    renderer.clear()
    return text()
  end

  local buf = window:get_buf()
  local drawing = true -- blink opens and places the popup itself when draw() returns
  renderer.preview(file, {
    show = function(img)
      if not drawing and not window:is_open() then
        return true -- closed while loading
      end
      local limits = require('cmp-image-preview').config
      local size = renderer.fit(
        img,
        math.min(limits.max_width, config.max_width, vim.o.columns - 2),
        math.min(limits.max_height, config.max_height, vim.o.lines - 2)
      )
      if not size then
        return false
      end
      config.min_width = 1 -- the default of 10 leaves a gap beside narrow images
      renderer.draw(buf, file, size)
      shown = { window = window, buf = buf, file = file, img = img, size = size }
      if not drawing then
        reposition()
      end
      vim.schedule(settle)
      return true
    end,
    blank = function()
      if not window:is_open() then
        return false
      end
      renderer.blank(buf)
      return true
    end,
    text = function()
      if drawing then
        return text()
      elseif window:is_open() then
        vim.bo[buf].modifiable = true
        text()
        vim.bo[buf].modifiable = false
        reposition()
      end
    end,
  })
  drawing = false
end

function M.refresh()
  local list = require('blink.cmp.completion.list')
  local docs = require('blink.cmp.completion.windows.documentation')
  local item = docs.win:is_open() and list.get_selected_item()
  if item then
    docs.shown_item = nil
    docs.show_item(list.context, item)
  end
end

function M.attach()
  if not package.loaded['blink.cmp'] then
    return false
  end
  local docs = require('blink.cmp.config').completion.documentation
  if docs.draw == draw then
    return true
  end
  user_draw = docs.draw
  docs.draw = draw

  local group = vim.api.nvim_create_augroup('cmp-image-preview.blink', {})
  vim.api.nvim_create_autocmd('VimResized', {
    group = group,
    callback = vim.schedule_wrap(function()
      if shown and shown.window:is_open() then
        reposition()
        settle()
      end
    end),
  })
  vim.api.nvim_create_autocmd('User', { group = group, pattern = 'BlinkCmpMenuClose', callback = renderer.clear })
  -- blink closes the popup alone when the next item has no documentation
  vim.api.nvim_create_autocmd('WinClosed', {
    group = group,
    callback = function(event)
      local buf = vim.api.nvim_win_get_buf(tonumber(event.match) --[[@as integer]])
      if renderer.current and renderer.current.buf == buf then
        renderer.clear()
      end
    end,
  })
  return true
end

return M
