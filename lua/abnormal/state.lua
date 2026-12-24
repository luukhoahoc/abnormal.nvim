-- What survives a restart of Neovim, in one JSON file.
local M = {}

local version = 1

function M.path()
  return vim.fs.joinpath(vim.fn.stdpath("data"), "abnormal", "state.json")
end

function M.read()
  local file = io.open(M.path(), "r")
  if not file then
    return {}
  end
  local text = file:read("*a")
  file:close()
  local ok, data = pcall(vim.json.decode, text, { luanil = { object = true, array = true } })
  if ok and type(data) == "table" and data.version == version then
    return data
  end
  -- Keep a file this version cannot read, because the next save would replace it.
  vim.uv.fs_rename(M.path(), M.path() .. ".unreadable")
  vim.notify("abnormal.nvim: could not read the saved state, moved it to " .. M.path() .. ".unreadable", vim.log.levels.WARN)
  return {}
end

-- Runs action while no other Neovim runs one. Saving takes milliseconds, so an older lock file was left by a crash.
-- Waits longer than that, and only goes on without the lock when the file cannot be created or removed.
local function with_lock(action)
  local lock = M.path() .. ".lock"
  local file, _, reason
  for _ = 1, 600 do
    file, _, reason = vim.uv.fs_open(lock, "wx", tonumber("600", 8))
    if file or reason ~= "EEXIST" then
      break
    end
    local stat = vim.uv.fs_stat(lock)
    if stat and os.time() - stat.mtime.sec > 1 then
      vim.uv.fs_unlink(lock)
    else
      vim.uv.sleep(5)
    end
  end
  local ok, result = pcall(action)
  if file then
    vim.uv.fs_close(file)
    vim.uv.fs_unlink(lock)
  end
  if not ok then
    error(result, 0)
  end
  return result
end

local function save(change)
  local data = M.read()
  data.version = version
  change(data)
  local temporary = M.path() .. "." .. vim.uv.os_getpid()
  local file, failure = io.open(temporary, "w")
  local ok = file ~= nil
  if file then
    ok, failure = file:write(vim.json.encode(data))
    file:close()
  end
  if ok then
    ok, failure = vim.uv.fs_rename(temporary, M.path())
  end
  if not ok then
    vim.notify("abnormal.nvim: could not save: " .. tostring(failure), vim.log.levels.ERROR)
  end
  return ok and true or false
end

-- change(data) edits what is in the file now, so another Neovim keeps what it saved. Returns true on success.
function M.update(change)
  vim.fn.mkdir(vim.fs.dirname(M.path()), "p")
  return with_lock(function()
    return save(change)
  end)
end

return M
