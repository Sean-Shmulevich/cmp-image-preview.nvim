---nvim-cmp has no hook for drawing documentation, so this wraps its docs view. The view does not
---fill its buffer again for the entry it already has: set that, and open() only places the popup.
local path = require('cmp-image-preview.path')
local renderer = require('cmp-image-preview.renderer')

---@type cmp-image-preview.Adapter
local M = {} ---@diagnostic disable-line: missing-fields

local attached = false

---Room for the image, by the same rules as nvim-cmp's docs view.
---@param view table position and size of the menu
---@param bottom_up boolean
---@return integer width, integer height
local function room(view, bottom_up)
  local limits = require('cmp-image-preview').config
  local docs = require('cmp.config').get().window.documentation
  local border = require('cmp.utils.window').get_border_info({ style = docs })
  local width = math.max(vim.o.columns - (view.col + view.width) - 1, view.col - 1)
  local height = bottom_up and view.row + view.height - 1 or vim.o.lines - view.row - 1
  if docs.max_width > 0 then
    width = math.min(width, docs.max_width)
  end
  if docs.max_height > 0 then
    height = math.min(height, docs.max_height)
  end
  return math.min(limits.max_width, width - border.horiz), math.min(limits.max_height, height - border.vert)
end

function M.refresh()
  local view = require('cmp').core.view
  local docs = view.docs_view
  local entry = docs.entry
  if entry and docs:visible() then
    local entries = view:_get_entries_view()
    docs.entry = nil
    docs:open(entry, entries:info(), entries.bottom_up)
  end
end

function M.attach()
  if attached or not package.loaded['cmp'] then
    return attached
  end
  attached = true
  local docs_view = require('cmp.view.docs_view')
  local open, close = docs_view.open, docs_view.close
  local loading = false

  docs_view.open = function(self, entry, view, bottom_up)
    local enabled = renderer.supported() and entry and view and require('cmp.config').get().window.documentation
    local file = enabled and path.from_item(entry:get_completion_item())
    if not file then
      renderer.clear()
      return open(self, entry, view, bottom_up)
    end
    renderer.preview(file, {
      show = function(img)
        local size = renderer.fit(img, room(view, bottom_up))
        if not size then
          return false
        end
        renderer.draw(self.window:get_buffer(), file, size)
        self.entry = entry
        open(self, entry, view, bottom_up)
        self.window:option('winblend', 0) -- blending changes the colour that holds the image id
        return true
      end,
      blank = function()
        if not self.window:visible() then
          return false
        end
        renderer.blank(self.window:get_buffer())
        self.entry = entry
        return true
      end,
      text = function(is_loading)
        self.entry = nil
        loading = is_loading
        open(self, entry, view, bottom_up) -- closes the view if the item has no documentation
        loading = false
      end,
    })
  end

  docs_view.close = function(self)
    if not loading then
      renderer.clear()
    end
    return close(self)
  end

  vim.api.nvim_create_autocmd('VimResized', {
    group = vim.api.nvim_create_augroup('cmp-image-preview.nvim_cmp', {}),
    callback = vim.schedule_wrap(M.refresh),
  })
  return true
end

return M
