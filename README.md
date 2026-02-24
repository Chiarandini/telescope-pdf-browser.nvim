# telescope-pdf-browser.nvim

A Telescope extension for browsing directories and opening files with the macOS
default application. PDF files display metadata (title, author, page count, etc.)
and an attempted first-page preview in the Telescope preview pane.


## Features

- **File browser** — browse any directory with Telescope's fuzzy finder
- **PDF metadata preview** — shows `pdfinfo` output (title, author, pages, …) for PDF files
- **Async preview** — PDF conversion via `pdftoppm` runs in the background and never blocks the editor
- **Native file opener** — `<CR>` opens the selected file with the macOS `open` command
- **Dependency checking** — `:PdfBrowserCheck` reports missing system tools with install instructions

## Requirements

- [nvim-telescope/telescope.nvim](https://github.com/nvim-telescope/telescope.nvim)
- [nvim-lua/plenary.nvim](https://github.com/nvim-lua/plenary.nvim)
- **poppler** system tools (`pdftoppm`, `pdfinfo`)

```bash
brew install poppler
```

## Installation

**lazy.nvim**

```lua
{
  "Chiarandini/telescope-pdf-browser.nvim",
  dependencies = {
    "nvim-telescope/telescope.nvim",
    "nvim-lua/plenary.nvim",
  },
  config = function()
    require("telescope").load_extension("pdf_browser")
  end,
}
```

**packer.nvim**

```lua
use {
  "Chiarandini/telescope-pdf-browser.nvim",
  requires = {
    "nvim-telescope/telescope.nvim",
    "nvim-lua/plenary.nvim",
  },
  config = function()
    require("telescope").load_extension("pdf_browser")
  end,
}
```

## Setup

Pass options inside `telescope.setup()`:

```lua
require("telescope").setup({
  extensions = {
    pdf_browser = {
      -- all keys are optional; defaults shown below
      preview_width = 800,  -- pixel width passed to pdftoppm
    },
  },
})

require("telescope").load_extension("pdf_browser")
```

Suggested keybindings:

```lua
local pdf = require("telescope").extensions.pdf_browser

-- Browse the current working directory
vim.keymap.set("n", "<leader>fo",
  function() pdf.browse(vim.fn.getcwd()) end,
  { desc = "Browse files (PDF preview)" })

-- Browse a fixed library directory
vim.keymap.set("n", "<leader>fb",
  function() pdf.browse(vim.fn.expand("~/Documents/Books")) end,
  { desc = "Browse books" })
```

## Usage

```
:Telescope pdf_browser
```

Opens the picker for the current working directory.

To browse a specific directory from Lua (e.g. from a keymap):

```lua
require("telescope").extensions.pdf_browser.browse("~/Documents")
```

Pressing `<CR>` on any entry opens the file with the macOS default application
(equivalent to double-clicking in Finder). The picker closes immediately.

To verify your system has the required tools:

```
:PdfBrowserCheck
```

## Configuration reference

| Option | Type | Default | Description |
|---|---|---|---|
| `preview_width` | `integer` | `800` | Pixel width passed to `pdftoppm -scale-to-x` when rendering the first page. Use a smaller value (e.g. `400`) for faster previews on slow machines. |

## How the PDF preview works

1. When a PDF file is focused in the picker, `pdftoppm` is started asynchronously
   with `-f 1 -l 1` to render only the first page.
2. The output image is written to a temporary directory as `p-1.png`.
3. On success, the preview buffer shows the image path plus `pdfinfo` metadata
   (title, author, subject, pages, creator, etc.).
4. The temporary directory is deleted after the job exits.

If `pdftoppm` or `pdfinfo` are not on `PATH` the preview pane shows a
diagnostic message with install instructions instead of attempting conversion.

## Troubleshooting

**"pdftoppm not found" / `:PdfBrowserCheck` shows MISSING**

```bash
brew install poppler
# if brew installs to a non-standard prefix:
echo 'export PATH="/opt/homebrew/bin:$PATH"' >> ~/.zshrc && source ~/.zshrc
```

**PDF preview never appears**

- Check that the file is a real PDF: `pdfinfo your-file.pdf`
- Check file permissions: `ls -la your-file.pdf`
- Reduce `preview_width` to `400` for faster conversion on large files

## Help

Full documentation is available in Neovim after installation:


```
:help telescope-pdf-browser
```
