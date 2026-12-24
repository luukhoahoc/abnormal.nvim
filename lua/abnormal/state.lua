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

-- Reads again before writing, so another Neovim keeps the fields it saved. Returns true on success.
function M.update(fields)
  local data = vim.tbl_extend("force", M.read(), fields, { version = version })
  vim.fn.mkdir(vim.fs.dirname(M.path()), "p")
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

return M
