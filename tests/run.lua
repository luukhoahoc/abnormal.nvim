-- Usage: nvim --headless -u NONE -l tests/run.lua [name]
-- Runs tests/<name>_spec.lua, or every spec when no name is given. Each spec gets its own Neovim.
local root = vim.fn.getcwd()
local deps = root .. "/.deps/agentic.nvim"

if vim.env.ABNORMAL_SPEC then
  vim.opt.runtimepath:prepend({ root, deps })
  package.path = root .. "/tests/?.lua;" .. package.path
  vim.o.swapfile = false
  local ok, problem = xpcall(dofile, debug.traceback, vim.env.ABNORMAL_SPEC)
  if not ok then
    io.stderr:write(problem .. "\n")
  end
  vim.cmd(ok and "qall!" or "cquit!")
  return
end

if not vim.uv.fs_stat(deps) then
  local agentic = dofile("lazy.lua")[1]
  assert(vim.system({ "git", "clone", "-q", "https://github.com/" .. agentic[1], deps }):wait().code == 0, "could not clone agentic.nvim")
  assert(vim.system({ "git", "-C", deps, "checkout", "-q", agentic.commit }):wait().code == 0, "could not check out the pinned commit")
end

local pattern = "tests/" .. (arg[1] or "*") .. "_spec.lua"
local specs = vim.fn.glob(pattern, true, true)
if #specs == 0 then
  io.stderr:write("no spec matches " .. pattern .. "\n")
  os.exit(1)
end

local failed = false
for _, spec in ipairs(specs) do
  -- Without -l, because only a normal headless Neovim resizes its screen.
  local command = { vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-c", "luafile tests/run.lua" }
  local result = vim.system(command, { text = true, env = { ABNORMAL_SPEC = spec, XDG_DATA_HOME = vim.fn.tempname(), XDG_STATE_HOME = vim.fn.tempname(), HERDR_PANE_ID = "" } }):wait(60000)
  local passed = result.code == 0 and result.signal == 0
  local output = vim.trim(result.stdout .. result.stderr)
  print((passed and "ok " or "FAILED ") .. spec .. (output ~= "" and "\n" .. output or ""))
  failed = failed or not passed
end
os.exit(failed and 1 or 0)
