-- Defines :ShellcheckMd at startup without loading the plugin's Lua modules.
-- Everything heavy is required inside the callbacks, so a lazy.nvim
-- `cmd = { "ShellcheckMd" }` stub and this file agree on the same entry point.
if vim.g.loaded_shellcheck_md then
  return
end
vim.g.loaded_shellcheck_md = true

vim.api.nvim_create_user_command("ShellcheckMd", function(args)
  require("shellcheck-md.commands").dispatch(args.fargs, args.bang)
end, {
  nargs = "*",
  bang = true,
  desc = "shellcheck-md",
  complete = function(arglead, cmdline, pos)
    return require("shellcheck-md.commands").complete(arglead, cmdline, pos)
  end,
})
