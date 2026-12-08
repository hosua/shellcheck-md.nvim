--- Showing a documentation URL inside Neovim. The order, always:
---
---   1. cache file `<data_dir>/SC2086.md` (a plain code-named file)
---   2. hit: go to 4
---   3. miss: `opentui-nvim html2md --url URL --redirects=same-origin` as a non-UI job (one per
---      page, killed after `fetch_timeout` ms and when Neovim quits); on success write stdout to
---      the cache atomically, on failure map stderr to a message and offer the browser
---   4. render: `opentui-nvim md view --file <cache file>` in opentui.nvim's float
---
--- The binary fetches, converts and renders; the float, its title and its legend come from
--- opentui.nvim (and so popup.nvim). Nothing window-related lives here.
local config = require "shellcheck-md.config"
local rules = require "shellcheck-md.rules"

local M = {}

--- File name for a cache entry: the source's name with anything path-like replaced.
--- @param name string
--- @return string
function M.safe_name(name)
  return (name:gsub("[^%w%._%-]", "_"))
end

--- Cache file for a page name (`SC2086`). Pure apart from reading the config and env.
--- @param name string
--- @return string
function M.cache_file(name)
  return config.data_dir() .. "/" .. M.safe_name(name) .. ".md"
end

--- True when a non-empty cache file exists.
--- @param path string
--- @return boolean
function M.cached(path)
  local st = vim.uv.fs_stat(path)
  return st ~= nil and st.type == "file" and st.size > 0
end

--- How many pages are cached.
--- @return integer
function M.count_cached()
  local n = 0
  for _, f in ipairs(vim.fn.glob(config.data_dir() .. "/*.md", false, true)) do
    if M.cached(f) then
      n = n + 1
    end
  end
  return n
end

--- Write `text` to `path` atomically: a temp file in the same directory, then a rename.
--- @param path string
--- @param text string
--- @return boolean ok, string|nil err
function M.write_atomic(path, text)
  local dir = vim.fn.fnamemodify(path, ":h")
  local made, merr = pcall(vim.fn.mkdir, dir, "p")
  if not made or vim.fn.isdirectory(dir) == 0 then
    return false, (tostring(merr):gsub("^Vim:E%d+: ", ""))
  end
  local tmp = ("%s.tmp.%d"):format(path, vim.uv.os_getpid())
  local fd, err = vim.uv.fs_open(tmp, "w", 420)
  if not fd then
    return false, err
  end
  local _, werr = vim.uv.fs_write(fd, text, 0)
  vim.uv.fs_close(fd)
  if werr then
    vim.uv.fs_unlink(tmp)
    return false, werr
  end
  local ok, rerr = vim.uv.fs_rename(tmp, path)
  if not ok then
    vim.uv.fs_unlink(tmp)
    return false, rerr
  end
  return true
end

--- Turn the binary's one-line stderr into a message for the user. Pure.
--- @param stderr string|nil
--- @param url string
--- @return string
function M.explain(stderr, url)
  local host = url:match "^%a+://([^/]+)" or url
  local line = vim.trim((stderr or ""):match "[^\n]+" or "")
  if line:find("redirected (", 1, true) and line:find("another host", 1, true) then
    return ("no page for this code (%s redirected to another host)"):format(host)
  end
  if line:find("could not fetch", 1, true) then
    local detail = line:match "could not fetch .-: (.+)$"
    -- Bun's errors end in a hint sentence ("Is the computer able to access the url?"); keep the cause.
    detail = detail and (detail:match "^(.-)%.%s" or detail:gsub("%.$", ""))
    return ("could not reach %s%s"):format(host, detail and (": " .. detail) or "")
  end
  if line:find "^timeout:" then
    return ("%s did not answer (%s)"):format(host, (line:gsub("^timeout:%s*", "")))
  end
  if line == "" then
    return "the converter printed nothing and no error"
  end
  return "the converter failed: " .. line
end

--- Tell the user what went wrong and, unless disabled, offer the browser.
--- @param reason string
--- @param url string
function M.fail(reason, url)
  vim.notify("shellcheck-md: " .. reason, vim.log.levels.ERROR, { title = "shellcheck-md" })
  if not config.get().offer_browser then
    return
  end
  vim.ui.select(
    { "Open in browser", "Dismiss" },
    { prompt = "shellcheck-md: " .. reason .. "\n" .. url },
    function(choice)
      if choice == "Open in browser" then
        M.browser(url)
      end
    end
  )
end

--- @param url string
--- @param label? string
function M.browser(url, label)
  local cmd, err = vim.ui.open(url)
  if not cmd then
    vim.notify(err or ("could not open " .. url), vim.log.levels.ERROR, { title = "shellcheck-md" })
    return
  end
  if config.get().notify then
    vim.notify(vim.trim((label or "") .. " " .. url), vim.log.levels.INFO, { title = "shellcheck-md" })
  end
end

--- Load opentui.nvim; a function so tests (and odd setups) can replace it.
--- @return boolean ok, table|string opentui_or_error
function M.load_opentui()
  return pcall(require, "opentui")
end

--- Step 4: render the cache file.
local function render(opentui, url, file, title, label)
  local cfg = config.get()
  local flags = vim.tbl_extend("force", { file = file, title = title }, cfg.view_flags)
  local called, err = pcall(opentui.open, opentui.argv("md view", flags), {
    title = label ~= "" and label or title,
    width = cfg.float.width,
    height = cfg.float.height,
    on_exit = function(code)
      if code ~= 0 then
        M.fail(
          ("the viewer exited with code %d (see :checkhealth shellcheck-md; the cached page is %s)"):format(
            code,
            vim.fn.fnamemodify(file, ":~")
          ),
          url
        )
      end
    end,
  })
  if not called then
    M.fail("could not start the viewer: " .. tostring(err), url)
  end
end

--- Fetches in flight, by cache file: `true` while starting, then the job handle. One converter
--- process per page at most, and none left behind when Neovim quits.
--- @type table<string, true|{ kill: fun(self: table, signal: integer|string) }>
local inflight = {}
local leave_hooked = false

--- Kill every converter still running (VimLeavePre, and for tests).
function M.kill_fetches()
  for file, job in pairs(inflight) do
    inflight[file] = nil
    if type(job) == "table" then
      pcall(job.kill, job, 9)
    end
  end
end

--- Pages being fetched right now.
--- @return integer
function M.fetching()
  return vim.tbl_count(inflight)
end

--- Run `opentui-nvim <args>` without a window. opentui.run has no way to stop an asynchronous job,
--- and html2md never gives up on a server that accepts and stays silent (a 46M process, forever),
--- so the job is started here with a deadline. `on_done(stdout, err)` runs on the main loop.
--- @param opentui table
--- @param args string[]
--- @param timeout_ms integer
--- @param on_done fun(stdout: string|nil, err: string|nil)
--- @return { kill: fun(self: table, signal: integer|string) } job
function M.spawn(opentui, args, timeout_ms, on_done)
  local cmd = vim.list_extend({ opentui.bin() }, args)
  return vim.system(
    cmd,
    { text = true, timeout = timeout_ms },
    vim.schedule_wrap(function(res)
      if res.code == 0 then
        on_done(res.stdout or "", nil)
      elseif res.code == 124 then
        on_done(nil, ("timeout: gave up after %ds"):format(math.floor(timeout_ms / 1000)))
      else
        on_done(nil, res.stderr or "")
      end
    end)
  )
end

--- Step 3: fetch and cache, then `done()`. A second request for a page that is already being
--- fetched does nothing: the first one renders it.
local function fetch(opentui, url, file, title, done)
  if inflight[file] then
    return
  end
  inflight[file] = true
  if not leave_hooked then
    leave_hooked = true
    vim.api.nvim_create_autocmd("VimLeavePre", {
      group = vim.api.nvim_create_augroup("shellcheck-md", { clear = true }),
      callback = M.kill_fetches,
    })
  end
  if config.get().notify then
    vim.notify(("shellcheck-md: fetching %s"):format(title), vim.log.levels.INFO, { title = "shellcheck-md" })
  end
  local args = opentui.argv("html2md", { url = url, redirects = "same-origin" })
  local started, job = pcall(M.spawn, opentui, args, config.get().fetch_timeout, function(stdout, err)
    inflight[file] = nil
    if not stdout then
      return M.fail(M.explain(err, url), url)
    end
    if vim.trim(stdout) == "" then
      return M.fail("the page converted to nothing", url)
    end
    local ok, werr = M.write_atomic(file, stdout .. "\n")
    if not ok then
      return M.fail(("could not write %s: %s"):format(file, tostring(werr)), url)
    end
    done()
  end)
  if not started then
    inflight[file] = nil
    M.fail("could not start the converter: " .. tostring(job), url)
  elseif inflight[file] == true then
    inflight[file] = job
  end
end

--- Show `url` the right way: rendered in Neovim when a source claims it, otherwise in the
--- browser. `opts.refresh` ignores the cache and fetches again.
--- @param url string
--- @param label? string
--- @param opts? { refresh: boolean|nil }
function M.show(url, label, opts)
  label = label or ""
  opts = opts or {}
  local source, title, name = rules.source_for(url)
  if not source then
    return M.browser(url, label)
  end
  local ok, opentui = M.load_opentui()
  if not ok then
    return M.fail("opentui.nvim is not installed or not on the runtimepath", url)
  end
  local file = M.cache_file(name)
  -- opentui.open and run need the binary; ask first so a missing one is explained here, with the
  -- browser offer, instead of failing silently inside opentui (which has already said why).
  local asked, err = pcall(opentui.ensure, function(ready, why)
    if not ready then
      return M.fail(
        "the opentui binary is not available" .. (why and (": " .. tostring(why)) or "") .. " (run :OpenTUI build)",
        url
      )
    end
    if not opts.refresh and M.cached(file) then
      return render(opentui, url, file, title, label)
    end
    fetch(opentui, url, file, title, function()
      render(opentui, url, file, title, label)
    end)
  end)
  if not asked then
    M.fail("could not start the viewer: " .. tostring(err), url)
  end
end

return M
