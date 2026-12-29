# cmp-image-preview.nvim

See the image while you complete its path.

![Moving through image files in the completion menu, each with its preview](assets/kitty.gif)

Select an image file in your completion menu, and its preview takes the place of the documentation.

## Features

- Works with **nvim-cmp**, **blink.cmp**, **mini.completion**, **coq_nvim** and Neovim's **built-in completion**
- Nothing to configure: it finds your completion menu by itself
- The box fits the image, from 1×1 icons to 4000×3000 photos
- PNG, JPEG, WebP, SVG, GIF, HEIC and more
- Loads on the first Insert mode, and never blocks typing
- Works over SSH
- Terminals without image support keep their normal menu

## Requirements

- Neovim 0.11+
- [snacks.nvim](https://github.com/folke/snacks.nvim), which draws the images. Its own `image` module can stay
  off: this plugin never turns on images in files or Markdown, and leaves your settings alone.
- [ImageMagick](https://imagemagick.org)
- A [supported terminal](#terminals)

## Installation

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  'Sean-Shmulevich/cmp-image-preview.nvim',
  dependencies = { 'folke/snacks.nvim' },
  event = { 'InsertEnter', 'CmdlineEnter' },
  opts = {},
}
```

`vim.pack` (Neovim 0.12+):

```lua
vim.pack.add({
  'https://github.com/folke/snacks.nvim',
  'https://github.com/Sean-Shmulevich/cmp-image-preview.nvim',
})
```

If no image shows, run `:checkhealth cmp-image-preview`.

## Configuration

Calling `setup()` is optional. These are the defaults:

```lua
require('cmp-image-preview').setup({
  max_width = 60, -- in cells, without the border
  max_height = 20,
  border = nil, -- built-in menu only; nil uses 'winborder', or "single"
})
```

nvim-cmp and blink.cmp keep the border and size limits of their own documentation window. The smaller
limit wins.

## Compatibility

### Completion menus

| Menu | How the preview is shown |
| --- | --- |
| [blink.cmp](https://github.com/saghen/blink.cmp) | in its documentation window; your own `documentation.draw` still draws other items |
| [nvim-cmp](https://github.com/hrsh7th/nvim-cmp) | in its documentation window |
| Built-in: `vim.lsp.completion`, `i_CTRL-X_CTRL-F` | in a window beside the menu |
| [mini.completion](https://github.com/nvim-mini/mini.completion) | in a window beside the menu |
| [coq_nvim](https://github.com/ms-jpq/coq_nvim) (Neovim 0.12+) | in a window beside the menu |

### Terminals

The terminal needs the [Kitty graphics protocol](https://sw.kovidgoyal.net/kitty/graphics-protocol/) with
Unicode placeholders.

| Terminal | Previews |
| --- | --- |
| [Kitty](https://sw.kovidgoyal.net/kitty/), [Ghostty](https://ghostty.org), [iTerm2](https://iterm2.com) 3.7.10+ | yes |
| tmux inside Kitty or Ghostty | yes, with `set -g allow-passthrough on` |
| WezTerm, Konsole, foot, Zellij | no, the normal menu |

| Ghostty, nvim-cmp | iTerm2, coq_nvim |
| --- | --- |
| ![Preview in Ghostty](assets/ghostty.png) | ![Preview in iTerm2](assets/iterm2.png) |

### Formats

PNG, JPEG, WebP, SVG, GIF, BMP, TIFF, HEIC, AVIF and ICO, as far as your ImageMagick can read them.

## Known limits

- Animated GIFs show their first frame.
- blink.cmp needs `completion.documentation.auto_show = true`, or its key to show documentation.
- The first preview of a large file can take a moment, because snacks.nvim converts it to PNG. After that
  it is cached.
- Over SSH, images travel through the connection, so the first preview of each file depends on its speed.
- Tried in real terminals on macOS only. On Linux, just the automated tests have run.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)

<sub>Photos in the demo: NASA, ESA, STScI, JPL and Space Science Institute (public domain).</sub>
