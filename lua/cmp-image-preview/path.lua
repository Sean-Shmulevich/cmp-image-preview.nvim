---Finds the image file behind a completion item, whichever menu it comes from.
local M = {}

local extensions = {}
for ext in ('png jpg jpeg gif webp bmp tif tiff heic heif avif svg ico'):gmatch('%a+') do
  extensions[ext] = true
end

---@param name any
---@return boolean
local function is_image(name)
  local ext = type(name) == 'string' and name:match('%.(%a+)$')
  return ext and extensions[ext:lower()] or false
end

---@param path string
---@return string?
local function existing(path)
  path = vim.fs.normalize(path)
  local stat = vim.uv.fs_stat(path)
  return stat and stat.type == 'file' and stat.size > 0 and path or nil
end

---@param path string
---@return boolean
local function is_absolute(path)
  return path:find('^[/~]') ~= nil or path:find('^%a:[/\\]') ~= nil
end

---The folder part of the path being typed: many menus only give the file name.
---@return string
local function typed_dir()
  local line = vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2])
  return line:match([=[([^%s"'`%(%[{<=|]*/)[^/]*$]=]) or ''
end

---Look beside the current file, then in the working directory.
---@param path string
---@return string?
local function find(path)
  if is_absolute(path) then
    return existing(path)
  end
  return existing(vim.fs.joinpath(vim.fs.dirname(vim.api.nvim_buf_get_name(0)), path))
    or existing(vim.fs.joinpath(vim.uv.cwd(), path))
end

---@param item table LSP completion item, or an entry of |complete-items|
---@return string? path absolute path of a non-empty image file
function M.from_item(item)
  local lsp = vim.tbl_get(item, 'user_data', 'nvim', 'lsp', 'completion_item') or item
  -- the path sources of blink.cmp (full_path) and nvim-cmp (path)
  local full = vim.tbl_get(lsp, 'data', 'full_path') or vim.tbl_get(lsp, 'data', 'path')
  if is_image(full) then
    return existing(full)
  end
  local edit = vim.tbl_get(lsp, 'textEdit', 'newText')
  for _, text in ipairs({ edit or '', lsp.insertText or '', lsp.label or '', item.word or '', item.abbr or '' }) do
    local name = type(text) == 'string' and vim.trim(text):gsub('^file://', '')
    if name and is_image(name) then
      local relative = name:gsub('^/', '') -- "/img/a.png" may start at the project, as on the web
      local file = is_absolute(name) and existing(name) or find(typed_dir() .. relative) or find(relative)
      if file then
        return file
      end
    end
  end
end

return M
