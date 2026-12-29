local M = {}

function M.check()
  local health = vim.health
  health.start('cmp-image-preview')

  if vim.fn.has('nvim-0.11') == 0 then
    return health.error('Neovim 0.11 or newer is needed')
  end
  local ok, snacks = pcall(require, 'snacks')
  if not ok then
    return health.error('snacks.nvim is not installed', { 'Get it from https://github.com/folke/snacks.nvim' })
  end
  health.ok('snacks.nvim is installed')

  if vim.fn.executable('magick') == 1 or vim.fn.executable('convert') == 1 then
    health.ok('ImageMagick is installed')
  else
    health.error('ImageMagick is not installed', { 'snacks.nvim measures and converts images with it' })
  end

  local renderer = require('cmp-image-preview.renderer')
  renderer.detect()
  vim.wait(1500, renderer.supported, 20)
  local terminal = snacks.image.terminal.env().name
  if renderer.supported() then
    health.ok('The terminal shows images: ' .. terminal)
  else
    health.warn('The terminal cannot show images in popups: ' .. (terminal ~= '' and terminal or 'unknown'), {
      'Use one with the Kitty graphics protocol and unicode placeholders: Kitty, Ghostty or iTerm2 3.7.10+',
    })
  end
  if vim.env.TMUX then
    local passthrough = vim.trim(vim.fn.system({ 'tmux', 'show', '-Apv', 'allow-passthrough' }))
    if passthrough == 'on' or passthrough == 'all' then
      health.ok('tmux lets images through')
    else
      health.warn('tmux blocks images', { 'Add to tmux.conf: set -g allow-passthrough on' })
    end
  end

  local menus = {
    { 'nvim_cmp', 'nvim-cmp' },
    { 'blink', 'blink.cmp' },
    { 'pum', 'built-in menu, mini.completion, coq_nvim' },
  }
  for _, menu in ipairs(menus) do
    if require('cmp-image-preview.adapters.' .. menu[1]).attach() then
      health.ok(menu[2] .. ': attached')
    else
      health.info(menu[2] .. ': not loaded')
    end
  end
end

return M
