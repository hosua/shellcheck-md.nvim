-- Cache paths, stderr mapping and the miss/hit flow of view.show, against a stubbed opentui
-- (ensure/argv/run/open), vim.ui.select, vim.ui.open and vim.notify.
local view = require "shellcheck-md.view"
local config = require "shellcheck-md.config"
local sc = require "shellcheck-md"

local URL = "https://www.shellcheck.net/wiki/SC2086"
local REDIRECT =
  "opentui-nvim: could not fetch https://www.shellcheck.net/wiki/SC9999: redirected (302) to https://github.com/koalaman/shellcheck/wiki/SC9999, another host (use --redirects=any to follow it)"
local REFUSED =
  "opentui-nvim: could not fetch https://www.shellcheck.net/wiki/SC2086: ECONNREFUSED: Unable to connect. Is the computer able to access the url?"

describe("paths", function()
  local saved
  local function with_env(xdg, home, fn)
    saved = { xdg = vim.env.XDG_DATA_HOME, home = vim.env.HOME }
    vim.env.XDG_DATA_HOME = xdg
    vim.env.HOME = home
    config.resolve {}
    local ok_, err = pcall(fn)
    vim.env.XDG_DATA_HOME, vim.env.HOME = saved.xdg, saved.home
    if not ok_ then
      error(err, 0)
    end
  end

  it("defaults to $XDG_DATA_HOME/shellcheck-md/SC####.md", function()
    with_env("/x/data", "/h", function()
      eq("/x/data/shellcheck-md", config.data_dir())
      eq("/x/data/shellcheck-md/SC2086.md", view.cache_file "SC2086")
    end)
  end)

  it("falls back to $HOME/.local/share when XDG_DATA_HOME is unset or empty", function()
    with_env(nil, "/h", function()
      eq("/h/.local/share/shellcheck-md/SC2086.md", view.cache_file "SC2086")
    end)
    with_env("", "/h", function()
      eq("/h/.local/share/shellcheck-md", config.data_dir())
    end)
  end)

  it("ignores a trailing slash and honours the data_dir option", function()
    with_env("/x/data/", "/h", function()
      eq("/x/data/shellcheck-md", config.data_dir())
      config.resolve { data_dir = "/custom/dir/" }
      eq("/custom/dir/SC1.md", view.cache_file "SC1")
    end)
  end)

  it("keeps a name from escaping the directory", function()
    with_env("/x", "/h", function()
      eq("/x/shellcheck-md/.._etc_passwd.md", view.cache_file "../etc/passwd")
    end)
  end)
end)

describe("explain (stderr to message)", function()
  it("a cross-host redirect means no page for this code", function()
    local m = view.explain(REDIRECT, "https://www.shellcheck.net/wiki/SC9999")
    ok(m:find "no page for this code", m)
    ok(m:find "www.shellcheck.net", m)
  end)
  it("a fetch error means could not reach the host, with the detail", function()
    local m = view.explain(REFUSED, URL)
    ok(m:find "could not reach www.shellcheck.net: ECONNREFUSED", m)
  end)
  it("only the first stderr line counts", function()
    ok(view.explain(REDIRECT .. "\nstack trace…", URL):find "no page for this code")
  end)
  it("anything else is passed through, empty stderr is named", function()
    eq("the converter failed: boom", view.explain("boom", URL))
    ok(view.explain("", URL):find "nothing")
    ok(view.explain(nil, URL):find "nothing")
  end)
end)

describe("write_atomic", function()
  it("creates the directory, writes, and leaves no temp file", function()
    local dir = tmpdir() .. "/deep/er"
    local f = dir .. "/SC1.md"
    ok(view.write_atomic(f, "# hi\n"))
    eq({ "# hi" }, vim.fn.readfile(f))
    eq({ f }, vim.fn.glob(dir .. "/*", false, true))
  end)
  it("replaces an existing file whole", function()
    local f = tmpdir() .. "/SC1.md"
    view.write_atomic(f, "old old old\n")
    view.write_atomic(f, "new\n")
    eq({ "new" }, vim.fn.readfile(f))
  end)
  it("reports an unwritable target instead of raising", function()
    local ok_, err = view.write_atomic("/proc/nope/SC1.md", "x")
    eq(false, ok_)
    ok(err)
  end)
end)

local env
local function stub()
  env = { opened = {}, ran = {}, jobs = {}, browser = {}, selects = {}, notes = {} }
  env.saved = {
    opentui = view.load_opentui,
    select = vim.ui.select,
    open = vim.ui.open,
    notify = vim.notify,
    spawn = view.spawn,
  }
  env.run_result = { stdout = "# SC2086\n\nbody" }
  local fake = {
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
  -- The converter job: records the args, answers at once (or later, with env.hold) and can be killed.
  view.spawn = function(_, args, timeout, on_done)
    env.ran[#env.ran + 1] = args
    env.timeout = timeout
    if env.run_throws then
      error "boom"
    end
    local job = {
      killed = nil,
      kill = function(self, sig)
        self.killed = sig
      end,
    }
    env.jobs[#env.jobs + 1] = job
    if env.hold then
      env.finish = function()
        on_done(env.run_result.stdout, env.run_result.err)
      end
    else
      on_done(env.run_result.stdout, env.run_result.err)
    end
    return job
  end
  view.load_opentui = function()
    if env.no_opentui then
      return false, "module 'opentui' not found"
    end
    return true, fake
  end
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
  env.dir = tmpdir()
  config.resolve { data_dir = env.dir }
end

local function unstub()
  view.kill_fetches()
  view.load_opentui, vim.ui.select, vim.ui.open, vim.notify, view.spawn =
    env.saved.opentui, env.saved.select, env.saved.open, env.saved.notify, env.saved.spawn
  config.resolve {}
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

local function errors()
  return vim.tbl_filter(function(n)
    return n[2] == vim.log.levels.ERROR
  end, env.notes)
end

describe("cache miss", function()
  case("runs html2md as a job, writes the file, then opens --file", function()
    sc.open "sc2086"
    eq(1, #env.ran)
    eq({ "html2md", { url = URL, redirects = "same-origin" } }, env.ran[1])
    eq(30000, env.timeout)
    eq({ "# SC2086", "", "body", "" }, vim.fn.readfile(env.dir .. "/SC2086.md", "b"))
    eq(1, #env.opened)
    local args = env.opened[1].args
    eq("md view", args[1])
    eq(env.dir .. "/SC2086.md", args[2].file)
    eq("SC2086", args[2].title)
    eq(nil, args[2].url)
    eq(nil, args[2].cache)
    eq("SC2086", env.opened[1].opts.title)
    eq({}, env.browser)
  end)

  case("accepts a bare number", function()
    sc.open(2086)
    eq(env.dir .. "/SC2086.md", env.opened[1].args[2].file)
  end)

  case("tells the user it is fetching", function()
    sc.open "SC2086"
    ok(env.notes[1][1]:find "fetching SC2086", vim.inspect(env.notes))
  end)

  case("a cross-host redirect says no page, offers the browser, caches nothing", function()
    env.run_result = { err = REDIRECT }
    env.choose = "Open in browser"
    sc.open "SC9999"
    eq({}, env.opened)
    eq({}, vim.fn.glob(env.dir .. "/*", false, true))
    local e = errors()
    ok(e[1][1]:find "no page for this code", vim.inspect(env.notes))
    ok(env.selects[1].prompt:find "no page for this code", "the reason stays on screen")
    eq({ "https://www.shellcheck.net/wiki/SC9999" }, env.browser)
  end)

  case("a network error says could not reach", function()
    env.run_result = { err = REFUSED }
    sc.open "SC2086"
    ok(errors()[1][1]:find "could not reach www.shellcheck.net", vim.inspect(env.notes))
    eq({}, env.opened)
    eq(1, #env.selects)
  end)

  case("empty output is not cached", function()
    env.run_result = { stdout = "  \n" }
    sc.open "SC2086"
    eq({}, vim.fn.glob(env.dir .. "/*", false, true))
    ok(errors()[1][1]:find "converted to nothing")
  end)

  case("an unwritable cache dir is reported", function()
    config.resolve { data_dir = "/proc/nope" }
    sc.open "SC2086"
    ok(errors()[1][1]:find "could not write", vim.inspect(env.notes))
    eq({}, env.opened)
  end)

  case("a run that throws is reported, not raised", function()
    env.run_throws = true
    local ok_ = pcall(sc.open, "SC2086")
    ok(ok_)
    ok(errors()[1][1]:find "could not start the converter", vim.inspect(env.notes))
  end)

  case("a second request while the page is being fetched starts no second converter", function()
    env.hold = true
    sc.open "SC2086"
    sc.open "SC2086"
    sc.open "2086"
    eq(1, #env.ran)
    eq(1, view.fetching())
    env.finish()
    eq(0, view.fetching())
    eq(1, #env.opened, "one viewer, not one per request")
  end)

  case("different pages are fetched side by side", function()
    env.hold = true
    sc.open "SC2086"
    sc.open "SC2087"
    eq(2, #env.ran)
    eq(2, view.fetching())
  end)

  case("a failed fetch can be asked for again", function()
    env.run_result = { err = REFUSED }
    sc.open "SC2086"
    eq(0, view.fetching())
    env.run_result = { stdout = "# SC2086\n" }
    sc.open "SC2086"
    eq(2, #env.ran)
    eq(1, #env.opened)
  end)

  case("a converter that cannot start does not block the page", function()
    env.run_throws = true
    sc.open "SC2086"
    eq(0, view.fetching())
    env.run_throws = false
    sc.open "SC2086"
    eq(1, #env.opened)
  end)

  case("quitting kills the converters still running", function()
    env.hold = true
    sc.open "SC2086"
    sc.open "SC2087"
    view.kill_fetches()
    eq(0, view.fetching())
    eq(9, env.jobs[1].killed)
    eq(9, env.jobs[2].killed)
  end)

  case("fetch_timeout is passed to the job", function()
    config.resolve { data_dir = env.dir, fetch_timeout = 1500 }
    sc.open "SC2086"
    eq(1500, env.timeout)
  end)

  case("a timeout says the host did not answer and caches nothing", function()
    env.run_result = { err = "timeout: gave up after 30s" }
    sc.open "SC2086"
    ok(errors()[1][1]:find "www.shellcheck.net did not answer %(gave up after 30s%)", vim.inspect(env.notes))
    eq({}, vim.fn.glob(env.dir .. "/*", false, true))
    eq({}, env.opened)
  end)

  case("dismissing the offer opens nothing", function()
    env.run_result = { err = REFUSED }
    env.choose = "Dismiss"
    sc.open "SC2086"
    eq({}, env.browser)
  end)

  case("no offer when offer_browser is off", function()
    config.resolve { data_dir = env.dir, offer_browser = false }
    env.run_result = { err = REFUSED }
    sc.open "SC2086"
    eq(0, #env.selects)
  end)
end)

describe("cache hit", function()
  case("skips the fetch and opens the cached file", function()
    vim.fn.writefile({ "# cached" }, env.dir .. "/SC2086.md")
    sc.open "SC2086"
    eq({}, env.ran)
    eq(1, #env.opened)
    eq(env.dir .. "/SC2086.md", env.opened[1].args[2].file)
    eq({ "# cached" }, vim.fn.readfile(env.dir .. "/SC2086.md"))
  end)

  case("an empty cache file counts as a miss", function()
    vim.fn.writefile({}, env.dir .. "/SC2086.md")
    sc.open "SC2086"
    eq(1, #env.ran)
  end)

  case("refresh fetches again and replaces the file", function()
    vim.fn.writefile({ "# stale" }, env.dir .. "/SC2086.md")
    sc.open("SC2086", { refresh = true })
    eq(1, #env.ran)
    eq("# SC2086", vim.fn.readfile(env.dir .. "/SC2086.md")[1])
    eq(1, #env.opened)
  end)

  case("a failed refresh keeps the old page", function()
    vim.fn.writefile({ "# stale" }, env.dir .. "/SC2086.md")
    env.run_result = { err = REFUSED }
    sc.open("SC2086", { refresh = true })
    eq({ "# stale" }, vim.fn.readfile(env.dir .. "/SC2086.md"))
    eq({}, env.opened)
  end)

  case("counts cached pages for health", function()
    vim.fn.writefile({ "a" }, env.dir .. "/SC1.md")
    vim.fn.writefile({ "b" }, env.dir .. "/SC2.md")
    vim.fn.writefile({}, env.dir .. "/SC3.md")
    eq(2, view.count_cached())
  end)
end)

describe("rendering options", function()
  case("passes extra view flags and float size", function()
    vim.fn.writefile({ "# c" }, env.dir .. "/SC2086.md")
    config.resolve { data_dir = env.dir, view_flags = { truecolor = true }, float = { width = 0.5 } }
    sc.open "SC2086"
    eq(true, env.opened[1].args[2].truecolor)
    eq(0.5, env.opened[1].opts.width)
  end)

  case("non-shellcheck urls open in the browser", function()
    view.show "https://example.com/x"
    eq({ "https://example.com/x" }, env.browser)
    eq({}, env.opened)
    eq({}, env.ran)
  end)
end)

describe("failure paths", function()
  case("missing opentui.nvim is reported", function()
    env.no_opentui = true
    sc.open "SC2086"
    ok(errors()[1][1]:find "opentui.nvim is not installed", vim.inspect(env.notes))
    eq(1, #env.selects)
  end)

  case("a missing binary is explained with the browser offer, no traceback", function()
    env.binary_missing = true
    env.choose = "Open in browser"
    local ok_, err = pcall(sc.open, "SC2086")
    ok(ok_, tostring(err))
    eq({}, env.opened)
    eq({}, env.ran)
    ok(errors()[1][1]:find "binary is not available", vim.inspect(env.notes))
    ok(errors()[1][1]:find "OpenTUI build")
    ok(env.selects[1].prompt:find "binary is not available", "the reason stays on screen in the prompt")
    eq({ URL }, env.browser)
  end)

  case("an ensure that throws is reported, not raised", function()
    local real = view.load_opentui
    view.load_opentui = function()
      return true, {
        ensure = function()
          error "boom"
        end,
      }
    end
    local ok_ = pcall(sc.open, "SC2086")
    view.load_opentui = real
    ok(ok_)
    ok(errors()[1][1]:find "could not start the viewer", vim.inspect(env.notes))
    eq(1, #env.selects)
  end)

  case("a viewer exit code other than 0 offers the browser", function()
    vim.fn.writefile({ "# c" }, env.dir .. "/SC2086.md")
    sc.open "SC2086"
    env.opened[1].opts.on_exit(1)
    ok(errors()[1][1]:find "exited with code 1", vim.inspect(env.notes))
    eq(1, #env.selects)
  end)

  case("a viewer that cannot start is reported", function()
    vim.fn.writefile({ "# c" }, env.dir .. "/SC2086.md")
    local real = view.load_opentui
    view.load_opentui = function()
      return true,
        {
          argv = function() end,
          ensure = function(cb)
            cb(true)
          end,
          open = function()
            error "boom"
          end,
        }
    end
    sc.open "SC2086"
    view.load_opentui = real
    ok(errors()[1][1]:find "could not start the viewer", vim.inspect(env.notes))
  end)

  case("garbage input is rejected before any work", function()
    sc.open "hello"
    eq({}, env.ran)
    ok(env.notes[1][1]:find "not a ShellCheck code")
  end)
end)

describe("command", function()
  case(":ShellcheckMd takes a code", function()
    require("shellcheck-md.commands").dispatch({ "2086" }, false)
    eq(env.dir .. "/SC2086.md", env.opened[1].args[2].file)
    eq(1, #env.ran)
  end)

  case(":ShellcheckMd refresh CODE and :ShellcheckMd! CODE refetch", function()
    vim.fn.writefile({ "# stale" }, env.dir .. "/SC2086.md")
    require("shellcheck-md.commands").dispatch({ "refresh", "2086" }, false)
    eq(1, #env.ran)
    require("shellcheck-md.commands").dispatch({ "2086" }, true)
    eq(2, #env.ran)
    require("shellcheck-md.commands").dispatch({ "2086" }, false)
    eq(2, #env.ran) -- cached again, no third fetch
  end)

  case(":ShellcheckMd with no argument and no code says usage", function()
    vim.cmd "enew!"
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "nothing" })
    require("shellcheck-md.commands").dispatch({}, false)
    ok(env.notes[1][1]:find "usage")
  end)

  case("completion offers refresh first, then codes", function()
    local c = require "shellcheck-md.commands"
    eq({ "refresh" }, c.complete("r", "ShellcheckMd r", 0))
    eq({}, c.complete("", "ShellcheckMd refresh 2086 x", 0))
  end)
end)

describe("setup map_gx", function()
  case("maps gx with the previous mapping as fallback", function()
    sc.setup { data_dir = env.dir, map_gx = true }
    local m = vim.fn.maparg("gx", "n", false, true)
    ok(m.callback, "gx is mapped")
    vim.keymap.del("n", "gx")
  end)
end)

describe("spawn (a real process)", function()
  local function wait(pred)
    return vim.wait(5000, pred, 20)
  end

  it("kills a converter that never answers and says so", function()
    local fake = {
      bin = function()
        return "sleep"
      end,
    }
    local got
    local job = view.spawn(fake, { "60" }, 300, function(out, err)
      got = { out, err }
    end)
    local pid = job.pid
    ok(pid and pid > 0, "no pid")
    ok(
      wait(function()
        return got ~= nil
      end),
      "the deadline never fired"
    )
    eq({ nil, "timeout: gave up after 0s" }, got)
    ok(
      wait(function()
        return vim.uv.kill(pid, 0) ~= 0
      end),
      "the process is still alive"
    )
  end)

  it("returns stdout of a converter that finishes", function()
    local fake = {
      bin = function()
        return "echo"
      end,
    }
    local got
    view.spawn(fake, { "# hi" }, 5000, function(out, err)
      got = { out, err }
    end)
    ok(wait(function()
      return got ~= nil
    end))
    eq({ "# hi\n" }, { got[1] })
  end)

  it("reports stderr and a non-zero exit", function()
    local fake = {
      bin = function()
        return "sh"
      end,
    }
    local got
    view.spawn(fake, { "-c", "echo oops >&2; exit 3" }, 5000, function(out, err)
      got = { out, err }
    end)
    ok(wait(function()
      return got ~= nil
    end))
    eq({ nil, "oops\n" }, got)
  end)
end)
