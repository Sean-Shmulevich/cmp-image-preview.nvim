---Image previews in the completion menu.
local M = {}

---@class cmp-image-preview.Opts
---@field max_width? integer widest preview in cells, without the border
---@field max_height? integer tallest preview in cells, without the border
---@field border? string|string[] border for the built-in menu, as in |nvim_open_win()|

---@class cmp-image-preview.Config: cmp-image-preview.Opts
---@field max_width integer
---@field max_height integer
M.config = {
  max_width = 60,
  max_height = 20,
  border = nil, -- 'winborder', or "single" if that is empty
}

---Optional: only needed to change the defaults.
---@param opts? cmp-image-preview.Opts
function M.setup(opts)
  M.config = vim.tbl_extend('force', M.config, opts or {})
end

---Attach to the completion menus that are loaded. Runs by itself, and is safe to repeat.
function M.attach()
  local attached = {} ---@type cmp-image-preview.Adapter[]
  for _, name in ipairs({ 'nvim_cmp', 'blink', 'pum' }) do
    local adapter = require('cmp-image-preview.adapters.' .. name) ---@type cmp-image-preview.Adapter
    if adapter.attach() then
      table.insert(attached, adapter)
    end
  end
  require('cmp-image-preview.renderer').detect(function()
    -- an image may have been selected before the terminal answered
    for _, adapter in ipairs(attached) do
      adapter.refresh()
    end
  end)
end

---@class cmp-image-preview.Adapter
---@field attach fun(): boolean whether the completion menu is loaded
---@field refresh fun() preview the selected item again

return M
