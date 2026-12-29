# Contributing

Bug reports and small, focused pull requests are welcome. Please add the output of
`:checkhealth cmp-image-preview` to bug reports. This plugin does one thing, so open an issue before
working on a new feature.

## Checks

CI runs these on Neovim 0.11, stable and nightly:

```sh
stylua --check lua plugin test
luacheck lua plugin test
sh test/deps.sh           # clones the pinned completion plugins into .deps
nvim -l test/run.lua      # all menus, or name some: cmp blink native lsp mini coq
nvim -l test/install.lua  # installs with lazy.nvim and vim.pack
```

The tests check sizes, positions and the commands sent to the terminal, not the pixels. To see the result,
run a menu with the test images in your own terminal: `sh test/run.sh blink /tmp/preview.sock`.

## Code

- `renderer.lua` is the only file that knows snacks.nvim; `path.lua` finds the file behind an item.
- Each file in `adapters/` connects one completion menu, with `attach()` and `refresh()`.
- Annotate functions with LuaCATS types, and comment on why rather than what.
