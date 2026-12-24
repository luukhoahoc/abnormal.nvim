-- What a note says about elements of a real page, also inside a frame and a shadow root.
-- Usage: nvim --headless -u NONE -l scripts/live_notes.lua. Needs agent-browser.
vim.opt.runtimepath:prepend(vim.fn.getcwd())
vim.o.termguicolors = true
local browser = require("abnormal.browser")
local page_notes = require("abnormal.page_notes")

local page = vim.fn.tempname() .. ".html"
vim.fn.writefile({
  '<!doctype html><body style="margin: 0; height: 3000px"><div style="height: 100px"></div>',
  "<button>Same</button><button>Same</button><br>",
  '<iframe id="help" style="margin-left: 200px" srcdoc="<button style=margin:30px>In a frame</button>"></iframe><br>',
  '<div id="host"></div>',
  "<script>host.attachShadow({ mode: 'open' }).innerHTML = '<p>text</p><button>In a shadow root</button>'</script>",
}, page)
local expected = {
  "body > button:nth-of-type(1)",
  "body > button:nth-of-type(2)",
  "#help",
  "button in the shadow root of #host",
  "body > button in the frame #help",
}

browser.setup(vim.api.nvim_create_buf(false, true), function() end)
browser.open(page, "/")
assert(vim.wait(30000, function()
  return not browser.loading
end))
local command = browser.command() .. " --json screenshot --annotate " .. vim.fn.tempname() .. ".png"
local elements = vim.json.decode(vim.fn.system(command)).data.annotations
local failed = #elements ~= #expected
for index, element in ipairs(elements) do
  local note
  page_notes.add(element.box, "element", "comment", function(text)
    note = text
  end)
  vim.wait(10000, function()
    return note
  end)
  local wanted = ("[%d] <page-data>element, %s</page-data>: comment"):format(index, expected[index])
  failed = failed or note ~= wanted
  print((note == wanted and "ok " or "FAILED ") .. tostring(note))
end
browser.close()
os.exit(failed and 1 or 0)
