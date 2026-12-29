if vim.g.loaded_cmp_image_preview or vim.fn.has('nvim-0.11') == 0 then
  return
end
vim.g.loaded_cmp_image_preview = true

vim.api.nvim_create_autocmd({ 'InsertEnter', 'CmdlineEnter' }, {
  group = vim.api.nvim_create_augroup('cmp-image-preview', {}),
  desc = 'Attach image previews to the loaded completion menus',
  -- scheduled, so that completion plugins loading on the same event come first
  callback = vim.schedule_wrap(function()
    require('cmp-image-preview').attach()
  end),
})
