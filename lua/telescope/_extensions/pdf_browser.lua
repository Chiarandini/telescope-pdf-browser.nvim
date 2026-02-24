local telescope = require("telescope")
local builtin    = require("telescope.builtin")
local previewers = require("telescope.previewers")
local actions    = require("telescope.actions")
local state      = require("telescope.actions.state")

local DEFAULT_CONFIG = {
  -- Width in pixels used when rendering the first PDF page via pdftoppm
  preview_width = 800,
}

local config = {}

-- ─── Dependencies ─────────────────────────────────────────────────────────────

local function check_deps()
  local has_pdftoppm = vim.fn.executable("pdftoppm") == 1
  local has_pdfinfo  = vim.fn.executable("pdfinfo")  == 1
  return {
    pdftoppm      = has_pdftoppm,
    pdfinfo       = has_pdfinfo,
    all_available = has_pdftoppm and has_pdfinfo,
  }
end

-- ─── PDF metadata ─────────────────────────────────────────────────────────────

---Run pdfinfo and return a list of lines to append to the preview buffer.
---@param pdf_path string  Absolute path to the PDF file.
---@return table
local function pdf_info_lines(pdf_path)
  local out = vim.fn.system("pdfinfo " .. vim.fn.shellescape(pdf_path))
  if vim.v.shell_error ~= 0 then
    return { "Could not retrieve PDF information." }
  end
  local lines = { "", "PDF Information:", string.rep("─", 50) }
  for line in out:gmatch("[^\r\n]+") do
    table.insert(lines, line)
  end
  return lines
end

-- ─── Previewer ────────────────────────────────────────────────────────────────

---Build the PDF buffer previewer.
---For PDF files: runs pdftoppm asynchronously and shows metadata + image path.
---For non-PDF files: shows a short informational message.
---@return table  Telescope buffer previewer
local function make_previewer()
  return previewers.new_buffer_previewer({
    title = "PDF Preview",

    get_buffer_by_name = function(_, entry)
      return entry.value
    end,

    define_preview = function(self, entry, _)
      local bufnr    = self.state.bufnr
      local pdf_path = vim.fn.fnamemodify(entry.cwd .. "/" .. entry.value, ":p")

      -- ── Non-PDF file ──────────────────────────────────────────────────────
      if not pdf_path:match("%.pdf$") then
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {
          "Not a PDF file",
          "File : " .. entry.value,
          "Type : " .. (entry.value:match("%.([^%.]+)$") or "unknown"),
        })
        return
      end

      -- ── Dependency check ──────────────────────────────────────────────────
      local deps = check_deps()
      if not deps.all_available then
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {
          "Cannot preview PDF — missing system dependencies:",
          "  pdftoppm : " .. (deps.pdftoppm and "ok" or "MISSING"),
          "  pdfinfo  : " .. (deps.pdfinfo  and "ok" or "MISSING"),
          "",
          "Install with:  brew install poppler",
        })
        return
      end

      -- ── Async conversion ──────────────────────────────────────────────────
      -- pdftoppm appends "-<page>.png" to the output prefix, so the first
      -- page is written to  <temp_dir>/p-1.png  (NOT p.png).
      local temp_dir     = vim.fn.tempname()
      local prefix       = temp_dir .. "/p"
      local output_image = prefix .. "-1.png"

      vim.fn.mkdir(temp_dir, "p")

      local cmd = string.format(
        "pdftoppm -f 1 -l 1 -png -scale-to-x %d -scale-to-y -1 %s %s",
        config.preview_width,
        vim.fn.shellescape(pdf_path),
        vim.fn.shellescape(prefix)
      )

      vim.fn.jobstart(cmd, {
        on_exit = function(_, exit_code)
          local lines
          if exit_code == 0 and vim.fn.filereadable(output_image) == 1 then
            lines = {
              "PDF Preview",
              "File  : " .. entry.value,
              "Image : " .. output_image,
            }
            vim.list_extend(lines, pdf_info_lines(pdf_path))
          else
            lines = {
              "PDF conversion failed.",
              "File: " .. entry.value,
            }
          end

          vim.schedule(function()
            if vim.api.nvim_buf_is_valid(bufnr) then
              vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
            end
          end)

          vim.fn.delete(temp_dir, "rf")
        end,
      })
    end,
  })
end

-- ─── Picker ───────────────────────────────────────────────────────────────────

---Open a Telescope file-browser picker rooted at `path`.
---Pressing <CR> opens the selected file with the macOS default application.
---PDF files show metadata and an attempted first-page preview.
---@param path string  Directory to browse (absolute or relative).
local function browse(path)
  local previewer = make_previewer()

  builtin.find_files({
    prompt_title = "Open File",
    cwd          = path,
    previewer    = previewer,

    attach_mappings = function(prompt_bufnr, map)
      local open_with_default = function()
        local entry = state.get_selected_entry()
        actions.close(prompt_bufnr)
        if entry then
          vim.fn.jobstart({ "open", entry.cwd .. "/" .. entry.value }, { detach = true })
        end
      end

      map("i", "<CR>", open_with_default)
      map("n", "<CR>", open_with_default)
      return true
    end,
  })
end

-- ─── System check ─────────────────────────────────────────────────────────────

---Check whether the required system tools are available and notify the user.
---@return boolean  true when all dependencies are present.
local function check_system()
  local deps = check_deps()
  local lines = {
    "[pdf_browser] System check:",
    "  pdftoppm : " .. (deps.pdftoppm and "ok" or "MISSING"),
    "  pdfinfo  : " .. (deps.pdfinfo  and "ok" or "MISSING"),
  }
  if not deps.all_available then
    table.insert(lines, "  Install with: brew install poppler")
  end
  vim.notify(
    table.concat(lines, "\n"),
    deps.all_available and vim.log.levels.INFO or vim.log.levels.WARN
  )
  return deps.all_available
end

-- ─── Extension registration ───────────────────────────────────────────────────

return telescope.register_extension({

  setup = function(ext_config, _)
    config = vim.tbl_deep_extend("force", DEFAULT_CONFIG, ext_config or {})

    -- :PdfBrowserCheck — verify pdftoppm and pdfinfo are on PATH
    vim.api.nvim_create_user_command("PdfBrowserCheck", function()
      check_system()
    end, { desc = "Check telescope-pdf-browser system dependencies" })
  end,

  exports = {
    -- :Telescope pdf_browser            → browse cwd
    -- :Telescope pdf_browser path=/some/dir
    pdf_browser = function(opts)
      opts = opts or {}
      browse(opts.path or vim.fn.getcwd())
    end,

    -- Expose browse() and check_system() for direct keymap use:
    --   require("telescope").extensions.pdf_browser.browse("~/Documents")
    --   require("telescope").extensions.pdf_browser.check_system()
    browse       = browse,
    check_system = check_system,
  },
})
