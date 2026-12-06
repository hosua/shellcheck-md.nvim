--- Frame snapshots of the page app through the binary's deterministic host: `opentui-nvim app
--- opentui/page.tsx` replays a key script in OpenTUI's test renderer (no terminal, no Neovim) and
--- writes a character frame per step, compared with tests/frames/<name>.txt.
--- `UPDATE_FRAMES=1 make integration` rewrites the goldens; read the diff and say why in the PR.
local M = {}

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
M.golden = root .. "/tests/frames"

--- @return string|nil core checkout, string|nil binary
function M.core()
  local ui_file = vim.api.nvim_get_runtime_file("lua/opentui/ui.lua", false)[1]
  if not ui_file then
    return nil
  end
  local core = vim.fn.fnamemodify(ui_file, ":p:h:h:h")
  local bin = core .. "/bin/opentui-nvim"
  if vim.fn.executable(bin) ~= 1 then
    return nil
  end
  return core, bin
end

--- Replay `steps` on the app `entry` with `args` and compare each `{ frame = name }` with its golden.
--- @param entry string the app's .tsx file
--- @param args table the app's args
--- @param steps table[] { key = "j" }, { wait = "idle" }, { frame = "name" }
--- @param size string "80x24"
--- @param theme? string a theme file name under the core's ts/test/fixtures (default theme_pinned.json)
function M.check_app(entry, args, steps, size, theme)
  local core, bin = M.core()
  assert(core, "opentui-nvim is not built")
  local out = vim.fn.tempname()
  vim.fn.mkdir(out, "p")
  vim.fn.writefile({ vim.json.encode(args) }, out .. "/args.json")
  vim.fn.writefile({ vim.json.encode(steps) }, out .. "/keys.json")
  local res = vim
    .system({
      bin,
      "app",
      entry,
      "--args-file=" .. out .. "/args.json",
      "--script=" .. out .. "/keys.json",
      "--frames=" .. out,
      "--size=" .. size,
      "--theme=" .. core .. "/ts/test/fixtures/" .. (theme or "theme_pinned.json"),
    })
    :wait()
  assert(res.code == 0, res.stderr)
  for _, step in ipairs(steps) do
    if step.frame then
      local frame = vim.fn.readfile(out .. "/" .. step.frame .. ".txt")
      local file = M.golden .. "/" .. step.frame .. ".txt"
      if vim.env.UPDATE_FRAMES == "1" then
        vim.fn.mkdir(M.golden, "p")
        vim.fn.writefile(frame, file)
      end
      assert(vim.uv.fs_stat(file), "no golden " .. file .. " (UPDATE_FRAMES=1 writes it)")
      eq(vim.fn.readfile(file), frame, step.frame)
    end
  end
  vim.fn.delete(out, "rf")
end

return M
