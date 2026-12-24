-- Git worktrees of the projects in the sidebar.
local config = require("abnormal.config")

local M = {}

-- { [root] = { { path, branch, main }, ... } } where root is the folder of the main worktree.
M.known = {}

-- callback(ok, output) runs on the main loop. output is the error text when ok is false.
local function git(folder, arguments, callback)
  local command = vim.list_extend({ "git", "-C", folder }, arguments)
  local ok, failure = pcall(vim.system, command, { text = true }, vim.schedule_wrap(function(result)
    callback(result.code == 0, result.code == 0 and result.stdout or vim.trim(result.stderr))
  end))
  if not ok then
    callback(false, failure)
  end
end

function M.parse(text)
  local worktrees = {}
  for line in vim.gsplit(text, "\n", { plain = true, trimempty = true }) do
    local key, value = line:match("^(%S+) ?(.*)$")
    if key == "worktree" then
      worktrees[#worktrees + 1] = { path = value, main = #worktrees == 0 }
    elseif key == "branch" then
      worktrees[#worktrees].branch = value:gsub("^refs/heads/", "")
    elseif key == "detached" then
      worktrees[#worktrees].branch = "detached"
    elseif key == "prunable" or key == "bare" then
      worktrees[#worktrees].hidden = true
    end
  end
  return vim.tbl_filter(function(worktree)
    return not worktree.hidden
  end, worktrees)
end

function M.refresh(root, callback)
  git(root, { "worktree", "list", "--porcelain" }, function(ok, output)
    if ok then
      M.known[root] = M.parse(output)
    end
    callback(M.known[root] or {})
  end)
end

-- Creates the branch when it does not exist yet, from what is checked out in folder.
-- callback(path, failure): one of them is nil.
function M.add(root, folder, branch, callback)
  local path = config.options.worktree_path(root, branch)
  git(folder, { "show-ref", "--verify", "--quiet", "refs/heads/" .. branch }, function(exists)
    local arguments = exists and { "worktree", "add", path, branch } or { "worktree", "add", "-b", branch, path }
    git(folder, arguments, function(ok, output)
      callback(ok and path or nil, not ok and output or nil)
    end)
  end)
end

-- Git refuses when there are changes or new files, because this never uses --force. The branch stays.
-- callback(failure): nil when the folder is gone.
function M.remove(root, path, callback)
  git(root, { "worktree", "remove", path }, function(ok, output)
    callback(not ok and output or nil)
  end)
end

return M
