local prose_filetypes = {
  "markdown",
  "tex",
  "plaintex",
  "quarto",
  "rmd",
  "text",
  "typst",
  "gitcommit",
  "mail",
}

return {
  "preservim/vim-pencil",
  lazy = false,
  init = function()
    vim.g["pencil#wrapModeDefault"] = "soft"
    vim.g["pencil#softDetectSample"] = 0 -- prevent YAML frontmatter / LaTeX preambles from triggering hard-wrap mode
    vim.g["pencil#cursorwrap"] = 1
    vim.g["pencil#conceallevel"] = 2 -- preserve VimTeX math cchars while concealing markup delimiters
    vim.g["pencil#concealcursor"] = "c"
  end,
  config = function()
    local augroup = vim.api.nvim_create_augroup("WritingSetup", { clear = true })

    vim.api.nvim_create_autocmd("FileType", {
      group = augroup,
      pattern = prose_filetypes,
      callback = function(ev)
        -- Soft-wrap mode: display-line j/k, 0/^/$, Up/Down (including Kanata arrow layer)
        local ok, err = pcall(vim.fn["pencil#init"], { wrap = "soft" })
        if not ok then
          vim.notify("vim-pencil init failed (run :Lazy sync): " .. tostring(err), vim.log.levels.WARN)
        end

        vim.opt_local.smoothscroll = true
        vim.opt_local.spell = true
        vim.opt_local.spelllang = { "en_us" }

        -- Granular undo breakpoints in insert mode so `u` does not wipe an entire paragraph
        for _, ch in ipairs({ ".", ",", "!", "?", ";" }) do
          vim.keymap.set("i", ch, ch .. "<C-g>u", { buffer = ev.buf, silent = true })
        end
      end,
    })

    vim.keymap.set("n", "<leader>ts", function()
      vim.opt_local.spell = not vim.opt_local.spell:get()
      vim.notify("Spellcheck: " .. (vim.opt_local.spell:get() and "ON" or "OFF"), vim.log.levels.INFO)
    end, { desc = "[T]oggle [S]pellcheck" })

    vim.keymap.set("n", "<leader>tp", "<cmd>TogglePencil<CR>", { desc = "[T]oggle [P]encil wrap mode" })

    vim.keymap.set("n", "<leader>du", function()
      vim.opt.hlsearch = true
      vim.fn.setreg("/", [[\<\(\w\+\)\>\_s\+\1\>]])
      local ok = pcall(vim.cmd, "normal! n")
      if not ok then
        vim.notify("No duplicated words found", vim.log.levels.INFO)
      end
    end, { desc = "Find [DU]plicated words" })
  end,
}
