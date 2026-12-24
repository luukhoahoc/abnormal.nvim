-- What git sees as changed in the worktree of a session.
local blocks = require("abnormal.blocks")
local rows = require("abnormal.rows")

local M = {}

local file_limit = 30

-- Splits the output of git diff into { path, added, removed, lines }.
function M.parse(text)
  local files, file, in_hunk = {}, nil, false
  for line in vim.gsplit(text, "\n", { plain = true, trimempty = true }) do
    if vim.startswith(line, "diff --git ") then
      file = { path = line:match(" b/(.+)$"), added = 0, removed = 0, lines = {} }
      files[#files + 1] = file
      in_hunk = false
    elseif vim.startswith(line, "@@") then
      in_hunk = true
      if #file.lines > 0 then
        file.lines[#file.lines + 1] = "@"
      end
    elseif in_hunk and not vim.startswith(line, "\\") then
      local sign = line:sub(1, 1)
      file.added = file.added + (sign == "+" and 1 or 0)
      file.removed = file.removed + (sign == "-" and 1 or 0)
      file.lines[#file.lines + 1] = line
    end
  end
  return files
end

local function draw(buf, files, untracked)
  local shown = { rows.row("") }
  if #files + #untracked == 0 then
    shown[2] = rows.row("  No changes in this worktree yet.", "AbDim")
  end
  for _, file in ipairs(files) do
    local count = ("+%d -%d  "):format(file.added, file.removed)
    shown[#shown + 1] = { segments = { { "  M ", "AbYellow" }, { file.path, "AbStrong" } }, right = { count, "AbDim" } }
  end
  for _, path in ipairs(untracked) do
    shown[#shown + 1] = { segments = { { "  A ", "AbGreen" }, { path, "AbStrong" } }, right = { "new  ", "AbDim" } }
  end
  for index = 1, math.min(#files, file_limit) do
    local file = files[index]
    shown[#shown + 1] = rows.row("")
    shown[#shown + 1] = rows.row("  " .. file.path, "AbDim")
    vim.list_extend(shown, blocks.patch_rows(file.path, file.lines, "  "))
  end
  rows.set(buf, shown)
end

local latest = 0

function M.clear(buf)
  latest = latest + 1
  rows.set(buf, { rows.row("") })
end

function M.refresh(buf, session)
  latest = latest + 1
  local request = latest
  local git = { "git", "-C", session.cwd, "-c", "core.quotepath=false" }
  local function run(arguments, callback)
    vim.system(vim.list_extend(vim.deepcopy(git), arguments), { text = true }, vim.schedule_wrap(function(result)
      -- A newer request or another session has taken over the panel.
      if request == latest then
        callback(result)
      end
    end))
  end
  -- The user's git config may change prefixes, colours or the diff tool.
  local diff_command = { "diff", "HEAD", "--no-color", "--no-ext-diff", "--unified=3", "--src-prefix=a/", "--dst-prefix=b/" }
  run(diff_command, function(diff)
    if diff.code ~= 0 then
      rows.set(buf, { rows.row(""), rows.row("  This folder has no git history to compare with.", "AbDim") })
      return
    end
    run({ "ls-files", "--others", "--exclude-standard" }, function(others)
      draw(buf, M.parse(diff.stdout), vim.split(others.stdout or "", "\n", { trimempty = true }))
    end)
  end)
end

return M
