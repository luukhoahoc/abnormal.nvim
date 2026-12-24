local t = require("helpers")
local edits = require("abnormal.edits")

t.equal(edits.parse_omp("@@:open a.lua\n@@:find\nold\n@@:rep\nnew\nmore\n@@:find\nx\n@@:before\nabove\n@@:open b.lua\n@@:find\ny\n@@:after\n\\@@:find"), {
  { path = "a.lua", old = { "old" }, new = { "new", "more" } },
  { path = "a.lua", old = { "x" }, new = { "above", "x" } },
  { path = "b.lua", old = { "y" }, new = { "y", "@@:find" } },
})
t.equal(edits.parse_omp("@@:open a.lua\n@@:find\nold\n@@:rep"), { { path = "a.lua", old = { "old" }, new = {} } }, "an empty replacement deletes")
for _, unknown in ipairs({ "*** Begin Patch", "@@:open a\n@@:move b", "@@:open a\n@@:find\nold", "" }) do
  t.equal(edits.parse_omp(unknown), nil, "unknown input is left alone: " .. unknown)
end

t.equal(edits.from_call({ file_path = "a", diffs = { { old = { "" }, new = { "x", "" } } } }, "/"), { { path = "a", old = {}, new = { "x" } } })

local function signs(old, new)
  local lines, added, removed = edits.diff({ old = old, new = new })
  return table.concat(vim.tbl_map(function(line)
    return line.sign
  end, lines)), added, removed
end

t.equal({ signs({ "a", "b" }, { "a", "x", "b" }) }, { " + ", 1, 0 })
t.equal({ signs({ "a", "b" }, { "b" }) }, { "- ", 0, 1 })
t.equal({ signs({}, { "a", "b" }) }, { "++", 2, 0 }, "a new file is all additions")
t.equal({ signs({ "a" }, {}) }, { "-", 0, 1 })

local old, new = {}, {}
for line = 1, 30 do
  old[line], new[line] = "line " .. line, "line " .. line
end
new[5], new[25] = "changed", "changed too"
t.equal({ signs(old, new) }, { "  -+  @  -+  ", 2, 2 }, "far changes are separated")
local lines = edits.diff({ old = old, new = new })
for _, line in ipairs(lines) do
  if line.sign == " " then
    t.equal(old[line.old], new[line.new], "context lines point at the same text")
  end
end
