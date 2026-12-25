local M = {}

function M.equal(actual, expected, message)
  if not vim.deep_equal(actual, expected) then
    error(("%s\nexpected: %s\nactual:   %s"):format(message or "values differ", vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

function M.wait(condition, message)
  if not vim.wait(5000, condition, 10) then
    error("timed out: " .. message, 2)
  end
end

function M.git(cwd, ...)
  local result = vim.system({ "git", "-C", cwd, "-c", "user.name=test", "-c", "user.email=test@example.com", ... }, { text = true }):wait()
  assert(result.code == 0, result.stderr)
  return vim.trim(result.stdout)
end

-- A repository named demo with one commit and a second worktree. Returns both paths.
function M.repository()
  local root = vim.fs.normalize(vim.fn.tempname())
  local main, other = root .. "/demo", root .. "/demo-other"
  vim.fn.mkdir(main, "p")
  vim.fn.writefile({ "one", "two" }, main .. "/notes.txt")
  M.git(main, "init", "-q", "-b", "main")
  M.git(main, "add", ".")
  M.git(main, "commit", "-q", "-m", "start")
  M.git(main, "worktree", "add", "-q", "-b", "other", other)
  return main, other
end

local agent_script = vim.fn.getcwd() .. "/tests/fake_agent.py"

function M.setup(options)
  require("abnormal").setup(vim.tbl_deep_extend("force", {
    agent = "fake",
    agents = { fake = { command = "python3", args = { agent_script }, permissions = { agent = {}, ask = {}, full = {} } } },
  }, options or {}))
end

function M.lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

return M
