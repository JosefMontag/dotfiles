-- General options
vim.cmd("filetype plugin indent on")
vim.opt.guifont = "InconsolataGo Nerd Font:h14"
vim.g.have_nerd_font = true
vim.o.autoread = true

-- Interface
vim.opt.number = true
vim.opt.relativenumber = false
vim.opt.signcolumn = "yes"
vim.opt.scrolloff = 4
vim.opt.colorcolumn = "80"
vim.opt.foldmethod = "marker"
vim.opt.wrap = true
vim.opt.linebreak = true
vim.opt.breakindent = true
vim.opt.smoothscroll = true
vim.opt.textwidth = 0
vim.opt.virtualedit = "block"
vim.opt.cursorline = false
vim.opt.termguicolors = true
vim.opt.timeoutlen = 500
vim.opt.splitright = true
vim.opt.splitbelow = true

-- Tabs and indentation
vim.opt.softtabstop = 2
vim.opt.tabstop = 2
vim.opt.shiftwidth = 2
vim.opt.expandtab = true
vim.opt.smartindent = true
vim.opt.list = true
vim.opt.listchars = { tab = "» ", trail = "·", nbsp = "␣" }

-- Searching
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.incsearch = true
vim.opt.inccommand = "split"

-- Undo and file handling
vim.opt.undofile = true
vim.opt.undodir = os.getenv("HOME") .. "/GD/4SYNCFILES/nvim/clutter/undo"
vim.opt.shadafile = os.getenv("HOME") .. "/GD/4SYNCFILES/nvim/clutter/main.shada"
vim.opt.swapfile = false
vim.opt.backup = false
vim.opt.autochdir = true

-- Auto-reload and conflict-safe autosave {{{1

vim.opt.updatetime = 3000

local uv = vim.uv or vim.loop
_G._autoreload_watchers = _G._autoreload_watchers or {}

local MAX_HASH_BYTES = 5 * 1024 * 1024

--- Compute a content-based SHA-256 fingerprint for `path`, falling back to
--- mtime/size metadata for unreadable or large/binary files.
local function disk_fingerprint(path)
  if not path or path == "" then
    return nil
  end
  local st = uv.fs_stat(path)
  if not st or st.type ~= "file" then
    return nil
  end
  if st.size == 0 then
    return "sha256:" .. vim.fn.sha256("")
  end
  if st.size <= MAX_HASH_BYTES then
    local fd = uv.fs_open(path, "r", 438)
    if fd then
      local chunks = {}
      local offset = 0
      local read_ok = true
      while offset < st.size do
        local chunk = uv.fs_read(fd, st.size - offset, offset)
        if not chunk or #chunk == 0 then
          read_ok = false
          break
        end
        table.insert(chunks, chunk)
        offset = offset + #chunk
      end
      uv.fs_close(fd)
      if read_ok then
        local data = #chunks == 1 and chunks[1] or table.concat(chunks)
        -- vim.fn.sha256 expects a NUL-free Lua string
        if not data:find("\0", 1, true) then
          return "sha256:" .. vim.fn.sha256(data)
        end
      end
    end
  end
  return string.format("stat:%d:%d:%d", st.mtime.sec, st.mtime.nsec or 0, st.size)
end

local function update_known_fp(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or vim.bo[bufnr].buftype ~= "" then
    return
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  vim.b[bufnr]._known_disk_fp = disk_fingerprint(path)
  vim.b[bufnr]._conflict_disk_fp = nil
end

local function stop_watcher(bufnr)
  local w = _G._autoreload_watchers[bufnr]
  if not w then
    return
  end
  _G._autoreload_watchers[bufnr] = nil
  if w.timer then
    pcall(function()
      w.timer:stop()
    end)
    if not w.timer:is_closing() then
      pcall(function()
        w.timer:close()
      end)
    end
  end
  if w.fs then
    pcall(function()
      w.fs:stop()
    end)
    if not w.fs:is_closing() then
      pcall(function()
        w.fs:close()
      end)
    end
  end
end

-- Close any stale watchers before re-registering (safe on hot reload)
for bufnr, _ in pairs(_G._autoreload_watchers) do
  stop_watcher(bufnr)
end

local function reload_if_changed(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_buf_is_loaded(bufnr) then
    return
  end
  if vim.bo[bufnr].buftype ~= "" then
    return
  end
  if vim.fn.mode() == "c" or vim.fn.getcmdwintype() ~= "" then
    return
  end
  local cur_path = vim.api.nvim_buf_get_name(bufnr)
  local cur_fp = disk_fingerprint(cur_path)
  if not cur_fp or cur_fp == vim.b[bufnr]._known_disk_fp then
    return
  end

  if not vim.bo[bufnr].modified then
    pcall(vim.cmd, "silent! checktime " .. bufnr)
    -- checktime ignores sub-second edits on some filesystems; fall back to edit! if still stale
    if
      vim.api.nvim_buf_is_valid(bufnr)
      and not vim.bo[bufnr].modified
      and vim.b[bufnr]._known_disk_fp ~= cur_fp
    then
      vim.api.nvim_buf_call(bufnr, function()
        local view = vim.fn.winsaveview()
        pcall(vim.cmd, "silent! edit!")
        pcall(vim.fn.winrestview, view)
      end)
      vim.notify(
        "Reloaded " .. vim.fs.basename(cur_path) .. " (changed on disk)",
        vim.log.levels.INFO
      )
    end
  elseif vim.b[bufnr]._conflict_disk_fp ~= cur_fp then
    vim.b[bufnr]._conflict_disk_fp = cur_fp
    vim.notify(
      "Conflict: "
        .. vim.fs.basename(cur_path)
        .. " changed on disk with unsaved edits (:e! to reload, :w! to overwrite)",
      vim.log.levels.WARN
    )
  end
end

local function watch_buffer(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_buf_is_loaded(bufnr) then
    stop_watcher(bufnr)
    return
  end
  if vim.bo[bufnr].buftype ~= "" then
    stop_watcher(bufnr)
    return
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" then
    stop_watcher(bufnr)
    return
  end
  local existing = _G._autoreload_watchers[bufnr]
  if existing and existing.path == path then
    return
  end
  stop_watcher(bufnr)

  local dir = vim.fs.dirname(path)
  local basename = vim.fs.basename(path)
  if not dir or dir == "" then
    return
  end
  local dir_stat = uv.fs_stat(dir)
  if not dir_stat or dir_stat.type ~= "directory" then
    return
  end

  local fs = uv.new_fs_event()
  local timer = uv.new_timer()
  if not fs or not timer then
    if timer and not timer:is_closing() then
      timer:close()
    end
    if fs and not fs:is_closing() then
      fs:close()
    end
    return
  end

  _G._autoreload_watchers[bufnr] = { fs = fs, timer = timer, path = path }

  local ok = pcall(function()
    fs:start(dir, {}, function(err, fname)
      if err then
        return
      end
      if fname ~= nil and fname ~= basename then
        return
      end
      timer:stop()
      timer:start(
        100,
        0,
        vim.schedule_wrap(function()
          if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_buf_is_loaded(bufnr) then
            stop_watcher(bufnr)
            return
          end
          if vim.bo[bufnr].buftype ~= "" then
            stop_watcher(bufnr)
            return
          end
          reload_if_changed(bufnr)
        end)
      )
    end)
  end)

  if not ok then
    stop_watcher(bufnr)
  end
end

local autoreload_group = vim.api.nvim_create_augroup("AutoReload", { clear = true })

vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "BufFilePost" }, {
  group = autoreload_group,
  callback = function(ev)
    update_known_fp(ev.buf)
    watch_buffer(ev.buf)
  end,
})

vim.api.nvim_create_autocmd("BufWritePost", {
  group = autoreload_group,
  callback = function(ev)
    update_known_fp(ev.buf)
    watch_buffer(ev.buf)
  end,
})

vim.api.nvim_create_autocmd("FileChangedShellPost", {
  group = autoreload_group,
  callback = function(ev)
    update_known_fp(ev.buf)
    vim.notify("Reloaded " .. vim.fs.basename(ev.file) .. " (changed on disk)", vim.log.levels.INFO)
  end,
})

vim.api.nvim_create_autocmd(
  { "FocusGained", "BufEnter", "WinEnter", "CursorHold", "CursorHoldI", "TermClose", "TermLeave" },
  {
    group = autoreload_group,
    nested = true,
    callback = function(ev)
      reload_if_changed(ev.buf)
    end,
  }
)

vim.api.nvim_create_autocmd({ "BufDelete", "BufUnload", "BufWipeout" }, {
  group = autoreload_group,
  callback = function(ev)
    stop_watcher(ev.buf)
  end,
})

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = autoreload_group,
  callback = function()
    for bufnr, _ in pairs(_G._autoreload_watchers) do
      stop_watcher(bufnr)
    end
  end,
})

-- Attach watchers to already-loaded buffers (e.g., on config hot reload)
for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_loaded(bufnr) then
    update_known_fp(bufnr)
    watch_buffer(bufnr)
  end
end

-- Main autosave logic
local function try_autosave(bufnr, always_warn)
  if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_buf_is_loaded(bufnr) then
    return
  end
  if
    not vim.bo[bufnr].modifiable
    or vim.bo[bufnr].readonly
    or not vim.bo[bufnr].modified
    or vim.bo[bufnr].buftype ~= ""
  then
    return
  end
  local file = vim.api.nvim_buf_get_name(bufnr)
  if file == "" or file:match("%.py$") then
    return
  end

  local cur_fp = disk_fingerprint(file)
  local known_fp = vim.b[bufnr]._known_disk_fp
  if known_fp and cur_fp and cur_fp ~= known_fp then
    if always_warn or vim.b[bufnr]._conflict_disk_fp ~= cur_fp then
      vim.b[bufnr]._conflict_disk_fp = cur_fp
      vim.notify(
        "Autosave skipped: "
          .. vim.fs.basename(file)
          .. " changed on disk (:e! to reload, :w! to overwrite)",
        vim.log.levels.WARN
      )
    end
    return
  end

  -- Disk content is verified unchanged (or file does not exist yet); write! avoids
  -- Neovim's interactive W12 prompt if external tools (e.g., Insync) touched mtime.
  local ok, err = pcall(vim.api.nvim_buf_call, bufnr, function()
    vim.cmd("silent write!")
  end)
  if not ok then
    vim.notify("Autosave failed: " .. tostring(err), vim.log.levels.ERROR)
  end
end

local autosave_group = vim.api.nvim_create_augroup("AutoSave", { clear = true })

vim.api.nvim_create_autocmd("InsertLeave", {
  group = autosave_group,
  nested = true,
  callback = function(ev)
    try_autosave(ev.buf, true)
  end,
  desc = "Auto-save on leaving insert mode if disk content is unchanged",
})

vim.api.nvim_create_autocmd("ModeChanged", {
  group = autosave_group,
  nested = true,
  pattern = { "i*:n", "R*:n" },
  callback = function(ev)
    try_autosave(ev.buf, true)
  end,
  desc = "Auto-save on Ctrl-C / Replace exit if disk content is unchanged",
})

vim.api.nvim_create_autocmd("TextChanged", {
  group = autosave_group,
  nested = true,
  callback = function(ev)
    try_autosave(ev.buf, false)
  end,
  desc = "Auto-save on normal-mode changes if disk content is unchanged",
})

-- Yank highlight and clipboard copy
vim.api.nvim_create_autocmd("TextYankPost", {
  desc = "Highlight when yanking text",
  group = vim.api.nvim_create_augroup("highlight-yank", { clear = true }),
  pattern = "*",
  callback = function()
    if vim.v.event.operator == "y" then
      vim.fn.system("xclip -selection primary -in", vim.fn.getreg('"'))
      vim.highlight.on_yank({ higroup = "YankHighlight", timeout = 200 })
    end
  end,
})

-- Disable auto-commenting on new lines
vim.api.nvim_create_autocmd("FileType", {
  pattern = "*",
  callback = function()
    vim.opt_local.formatoptions:remove("t")
  end,
})

-- Show diagnostics automatically when the mouse hovers
vim.diagnostic.config({
  virtual_text = false, -- This hides the "annoying" inline messages
  signs = true,        -- This keeps the sideline (gutter) indicators
  underline = true,    -- This keeps the wavy lines under errors
  update_in_insert = false,
  severity_sort = true,
})
local diagnostics_group = vim.api.nvim_create_augroup("DiagnosticsFloat", { clear = true })
vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
  group = diagnostics_group,
  callback = function()
    vim.diagnostic.open_float(nil, {
      focus = false,
      scope = "cursor",
      border = "rounded",
    })
  end,
})
