local t = require("helpers")

local function loaded()
  return vim.tbl_filter(function(name)
    return vim.startswith(name, "abnormal") or vim.startswith(name, "agentic")
  end, vim.tbl_keys(package.loaded))
end

vim.cmd("runtime plugin/abnormal.lua")
t.equal(loaded(), {}, "nothing may load before the workspace opens")
t.equal(vim.fn.exists(":Abnormal"), 2, "the command exists")

local names = vim.tbl_map(function(spec)
  return spec[1]
end, dofile("lazy.lua"))
t.equal(names, {
  "carlos-algms/agentic.nvim",
  "esmuellert/codediff.nvim",
  "georgeguimaraes/review.nvim",
  "jellydn/tiny-term.nvim",
  "nvim-mini/mini.pick",
}, "lazy.lua lists the whole set")

-- A different agentic.nvim must be reported, and the workspace must not open half working.
require("agentic.session_manager")._build_handlers = nil
local message
vim.notify = function(text)
  message = text
end
t.setup()
t.equal(require("abnormal.agents").start({ cwd = vim.fn.getcwd() }), nil, "no session starts")
assert(message:find("agentic.session_manager._build_handlers", 1, true), message)

-- Without agentic.nvim the user is told how to install it.
vim.opt.runtimepath:remove(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.api.nvim_get_runtime_file("lua/agentic/init.lua", false)[1]))))
t.equal(require("abnormal.agents").start({ cwd = vim.fn.getcwd() }), nil, "no session starts")
assert(message:find("not installed. Run :Lazy update abnormal.nvim", 1, true), message)
