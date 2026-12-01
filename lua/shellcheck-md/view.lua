--- Rendering a documentation URL inside Neovim through opentui.nvim, and the
--- failure paths around it. The binary does the fetching, the HTML to markdown
--- conversion and the viewer; the float, its title and its key legend come from
--- opentui.nvim (and so popup.nvim). Nothing window-related lives here.
local config = require "shellcheck-md.config"
local rules = require "shellcheck-md.rules"

local M = {}

--- Cache file the binary uses for a URL (sha256 of the URL, first 24 hex chars).
--- @param url string
--- @return string
function M.cache_file(url)
  return config.cache_dir() .. "/" .. vim.fn.sha256(url):sub(1, 24) .. ".md"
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

--- Ask the site whether `url` is a real page. shellcheck.net answers an unknown
--- code with a redirect to GitHub, which the viewer would happily render.
--- Calls `cb(true)` or `cb(false, reason)`. Without curl the check is skipped.
--- @param url string
--- @param cb fun(ok: boolean, reason: string|nil)
function M.check(url, cb)
  if vim.fn.executable "curl" == 0 then
    return cb(true)
  end
  local Job = require "plenary.job"
  Job:new({
    command = "curl",
    args = { "-s", "-o", "/dev/null", "-m", tostring(config.get().check_timeout), "-w", "%{http_code}", url },
    on_exit = function(j, code)
      vim.schedule(function()
        local status = tonumber(vim.trim(table.concat(j:result(), ""))) or 0
        if code ~= 0 or status == 0 then
          cb(false, "no network: could not reach " .. url:match "^%a+://([^/]+)")
        elseif status == 200 then
          cb(true)
        else
          cb(false, ("the site has no page for this code (HTTP %d)"):format(status))
        end
      end)
    end,
  }):start()
end

--- Load opentui.nvim; a function so tests (and odd setups) can replace it.
--- @return boolean ok, table|string opentui_or_error
function M.load_opentui()
  return pcall(require, "opentui")
end

--- @param url string
--- @param title string
--- @param label string
local function launch(url, title, label)
  local ok, opentui = M.load_opentui()
  if not ok then
    return M.fail("opentui.nvim is not installed or not on the runtimepath", url)
  end
  local cfg = config.get()
  local flags = vim.tbl_extend("force", { url = url, title = title, cache = config.cache_dir() }, cfg.view_flags)
  -- opentui.open returns silently when the binary cannot be built or found, so ask first and
  -- turn a "no" into a message with the browser offer. opentui has already said why on its own.
  local asked, err = pcall(opentui.ensure, function(ready, why)
    if not ready then
      return M.fail(
        "the opentui binary is not available" .. (why and (": " .. tostring(why)) or "") .. " (run :OpenTUI build)",
        url
      )
    end
    local called, oerr = pcall(opentui.open, opentui.argv("md view", flags), {
      title = label ~= "" and label or title,
      width = cfg.float.width,
      height = cfg.float.height,
      on_exit = function(code)
        if code ~= 0 then
          M.fail(
            ("the viewer exited with code %d (no network, a redirect to another host, or a binary failure: see :checkhealth shellcheck-md)"):format(
              code
            ),
            url
          )
        end
      end,
    })
    if not called then
      M.fail("could not start the viewer: " .. tostring(oerr), url)
    end
  end)
  if not asked then
    M.fail("could not start the viewer: " .. tostring(err), url)
  end
end

--- Show `url` the right way: rendered in Neovim when a source claims it,
--- otherwise in the browser.
--- @param url string
--- @param label? string
function M.show(url, label)
  label = label or ""
  local source, title = rules.source_for(url)
  if not source then
    return M.browser(url, label)
  end
  local cfg = config.get()
  local cached = vim.uv.fs_stat(M.cache_file(url)) ~= nil
  if source.known and cfg.check_code and not cached then
    return M.check(url, function(ok, why)
      if ok then
        launch(url, title, label)
      else
        M.fail(why, url)
      end
    end)
  end
  launch(url, title, label)
end

return M
