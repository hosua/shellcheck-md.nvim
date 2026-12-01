-- view.show / shellcheck-md.open against a stubbed opentui, ui.select, ui.open and curl check.
local view = require "shellcheck-md.view"
local config = require "shellcheck-md.config"
local sc = require "shellcheck-md"

local URL = "https://www.shellcheck.net/wiki/SC2086"

local env
local function stub()
  env = { opened = {}, browser = {}, selects = {}, notes = {}, checked = {} }
  env.saved = {
    opentui = package.loaded.opentui,
    select = vim.ui.select,
    open = vim.ui.open,
    notify = vim.notify,
    check = view.check,
  }
  package.loaded.opentui = {
    argv = function(sub, flags)
      return { sub, flags }
    end,
    ensure = function(cb)
      if env.binary_missing then
        return cb(false)
      end
      cb(true)
    end,
    open = function(args, opts)
      env.opened[#env.opened + 1] = { args = args, opts = opts }
    end,
  }
  vim.ui.select = function(items, o, cb)
    env.selects[#env.selects + 1] = { items = items, prompt = o.prompt }
    if env.choose then
      cb(env.choose)
    end
  end
  vim.ui.open = function(u)
    env.browser[#env.browser + 1] = u
    return {}, nil
  end
  vim.notify = function(msg, level)
    env.notes[#env.notes + 1] = { msg, level }
  end
  view.check = function(u, cb)
    env.checked[#env.checked + 1] = u
    cb(env.check_ok ~= false, env.check_why)
  end
  config.resolve { cache = tmpdir() }
end

local function unstub()
  package.loaded.opentui = env.saved.opentui
  vim.ui.select, vim.ui.open, vim.notify, view.check =
    env.saved.select, env.saved.open, env.saved.notify, env.saved.check
end

local function case(name, fn)
  it(name, function()
    stub()
    local ok_, err = pcall(fn)
    unstub()
    if not ok_ then
      error(err, 0)
    end
  end)
end

describe("rendering", function()
  case("renders a shellcheck page through opentui md view", function()
    sc.open "sc2086"
    eq({ URL }, env.checked)
    eq(1, #env.opened)
    local args = env.opened[1].args
    eq("md view", args[1])
    eq(URL, args[2].url)
    eq("SC2086", args[2].title)
    eq(config.cache_dir(), args[2].cache)
    eq("SC2086", env.opened[1].opts.title)
    eq({}, env.browser)
  end)

  case("accepts a bare number", function()
    sc.open(2086)
    eq(URL, env.opened[1].args[2].url)
  end)

  case("skips the existence check when the page is cached", function()
    local f = view.cache_file(URL)
    vim.fn.mkdir(vim.fn.fnamemodify(f, ":h"), "p")
    vim.fn.writefile({ "# cached" }, f)
    sc.open "SC2086"
    eq({}, env.checked)
    eq(1, #env.opened)
  end)

  case("cache file name is the binary's: sha256(url) first 24 hex", function()
    local name = vim.fn.fnamemodify(view.cache_file(URL), ":t")
    ok(name:match "^%x+%.md$" and #name == 27, name)
  end)

  case("passes extra view flags and float size", function()
    config.resolve { cache = tmpdir(), view_flags = { main = true }, float = { width = 0.5 } }
    sc.open "SC2086"
    eq(true, env.opened[1].args[2].main)
    eq(0.5, env.opened[1].opts.width)
  end)

  case("non-shellcheck urls open in the browser", function()
    view.show "https://example.com/x"
    eq({ "https://example.com/x" }, env.browser)
    eq({}, env.opened)
  end)
end)

describe("failure paths", function()
  case("unknown code: says why and offers the browser", function()
    env.check_ok, env.check_why = false, "the site has no page for this code (HTTP 302)"
    env.choose = "Open in browser"
    sc.open "SC9999"
    eq({}, env.opened)
    ok(env.notes[1][1]:find "no page for this code", env.notes[1][1])
    eq(vim.log.levels.ERROR, env.notes[1][2])
    eq({ "https://www.shellcheck.net/wiki/SC9999" }, env.browser)
  end)

  case("dismissing the offer opens nothing", function()
    env.check_ok, env.check_why = false, "no network: could not reach www.shellcheck.net"
    env.choose = "Dismiss"
    sc.open "SC2086"
    eq({}, env.browser)
    eq(1, #env.selects)
  end)

  case("no offer when offer_browser is off", function()
    config.resolve { cache = tmpdir(), offer_browser = false }
    env.check_ok, env.check_why = false, "boom"
    sc.open "SC2086"
    eq(0, #env.selects)
  end)

  case("missing opentui.nvim is reported", function()
    local real = view.load_opentui
    view.load_opentui = function()
      return false, "module 'opentui' not found"
    end
    local ok_ = pcall(sc.open, "SC2086")
    view.load_opentui = real
    ok(ok_)
    ok(env.notes[1][1]:find "opentui.nvim is not installed", vim.inspect(env.notes))
    eq(1, #env.selects)
  end)

  case("a missing binary is explained with the browser offer, no traceback", function()
    env.binary_missing = true
    env.choose = "Open in browser"
    local ok_, err = pcall(sc.open, "SC2086")
    ok(ok_, tostring(err))
    eq({}, env.opened)
    ok(env.notes[1][1]:find "binary is not available", vim.inspect(env.notes))
    ok(env.selects[1].prompt:find "binary is not available", "the reason stays on screen in the prompt")
    ok(env.notes[1][1]:find "OpenTUI build")
    eq({ URL }, env.browser)
  end)

  case("an ensure that throws is reported, not raised", function()
    package.loaded.opentui.ensure = function()
      error "boom"
    end
    local ok_ = pcall(sc.open, "SC2086")
    ok(ok_)
    ok(env.notes[1][1]:find "could not start the viewer", vim.inspect(env.notes))
    eq(1, #env.selects)
  end)

  case("a viewer exit code other than 0 offers the browser", function()
    sc.open "SC2086"
    env.opened[1].opts.on_exit(1)
    ok(env.notes[1][1]:find "exited with code 1", vim.inspect(env.notes))
    eq(1, #env.selects)
  end)

  case("a viewer that cannot start is reported", function()
    package.loaded.opentui.open = function()
      error "boom"
    end
    sc.open "SC2086"
    ok(env.notes[1][1]:find "could not start the viewer", vim.inspect(env.notes))
  end)

  case("garbage input is rejected before any work", function()
    sc.open "hello"
    eq({}, env.checked)
    ok(env.notes[1][1]:find "not a ShellCheck code")
  end)
end)

describe("command", function()
  case(":ShellcheckMd takes a code", function()
    require("shellcheck-md.commands").dispatch({ "2086" }, false)
    eq(URL, env.opened[1].args[2].url)
  end)
  case(":ShellcheckMd with no argument and no code says usage", function()
    vim.cmd "enew!"
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "nothing" })
    require("shellcheck-md.commands").dispatch({}, false)
    ok(env.notes[1][1]:find "usage")
  end)
end)

describe("setup map_gx", function()
  case("maps gx with the previous mapping as fallback", function()
    sc.setup { cache = tmpdir(), map_gx = true }
    local m = vim.fn.maparg("gx", "n", false, true)
    ok(m.callback, "gx is mapped")
    vim.keymap.del("n", "gx")
  end)
end)
