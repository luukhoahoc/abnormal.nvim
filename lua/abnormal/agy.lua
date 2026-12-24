-- agy has no switch for asking before every step. It reads that from its settings, so asking needs a second
-- settings file. Everything else there is a link to the real one: the login, the history and the skills.
local M = {}

local function link_all(from, to, except)
  vim.fn.mkdir(to, "p", "0700")
  for name in vim.fs.dir(from) do
    local target = vim.fs.joinpath(to, name)
    local source = vim.fs.joinpath(from, name)
    local link = vim.uv.fs_readlink(target)
    if link and link ~= source then
      vim.uv.fs_unlink(target)
    end
    if name ~= except and not vim.uv.fs_lstat(target) then
      vim.uv.fs_symlink(source, target)
    end
  end
end

-- Returns the folder for agy's --gemini-dir. Your own settings are only read.
function M.asking_folder(home)
  home = home or vim.fs.joinpath(vim.uv.os_homedir(), ".gemini")
  local folder = vim.fs.joinpath(vim.fn.stdpath("state"), "abnormal", "agy-ask")
  local app = "antigravity-cli"
  link_all(home, folder, app)
  link_all(vim.fs.joinpath(home, app), vim.fs.joinpath(folder, app), "settings.json")

  local settings = {}
  local file = io.open(vim.fs.joinpath(home, app, "settings.json"), "r")
  if file then
    local ok, content = pcall(vim.json.decode, file:read("*a"))
    settings = ok and content or {}
    file:close()
  end
  settings.toolPermission = "strict"
  -- An allow list would let those tools run without asking.
  settings.permissions = nil
  local copy = assert(io.open(vim.fs.joinpath(folder, app, "settings.json"), "w"))
  copy:write(vim.json.encode(settings))
  copy:close()
  return folder
end

return M
