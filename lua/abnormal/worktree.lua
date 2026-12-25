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

-- Local branches, and those of remotes that have no local branch yet. The newest commit comes first.
-- callback({ { name, ref, age, remote, path }, ... }, failure): path is the worktree that has the branch checked out.
function M.branches(root, callback)
  local fields = { "refname", "committerdate:relative", "symref", "worktreepath" }
  local format = "--format=%(" .. table.concat(fields, ")%09%(") .. ")"
  git(root, { "for-each-ref", "--sort=-committerdate", format, "refs/heads", "refs/remotes" }, function(ok, output)
    if not ok then
      callback({}, output)
      return
    end
    local branches, is_local = {}, {}
    for line in vim.gsplit(output, "\n", { plain = true, trimempty = true }) do
      local ref, age, target, path = unpack(vim.split(line, "\t", { plain = true }))
      local remote, name = ref:match("^refs/remotes/([^/]+)/(.+)$")
      if not remote then
        name = ref:gsub("^refs/heads/", "")
        is_local[name] = true
      end
      -- The folder can be gone, and a bare repository is no place to work in.
      local has_files = path ~= "" and vim.uv.fs_stat(path .. "/.git")
      -- origin/HEAD is another name for a branch that is listed anyway.
      if not remote or target == "" then
        branches[#branches + 1] = { name = name, ref = ref, age = age, remote = remote, path = has_files and path or nil }
      end
    end
    callback(vim.tbl_filter(function(branch)
      return not branch.remote or not is_local[branch.name]
    end, branches))
  end)
end

-- Checks out a branch in a new folder.
-- options: track creates the branch from this branch of a remote, start creates it from this commit or branch.
-- callback(path, failure): one of them is nil.
function M.add(root, folder, branch, options, callback)
  local path = config.options.worktree_path(root, branch)
  local arguments = { "worktree", "add", path, branch }
  if options.track then
    arguments = { "worktree", "add", "--track", "-b", branch, path, options.track }
  elseif options.start then
    -- Without --no-track, a branch that starts from origin/main would push to it.
    arguments = { "worktree", "add", "--no-track", "-b", branch, path, options.start }
  end
  git(folder, arguments, function(ok, output)
    callback(ok and path or nil, not ok and output or nil)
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
