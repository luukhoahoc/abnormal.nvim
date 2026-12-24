-- Try the plugin without changing your own Neovim config. Run it inside any git project:
--   nvim -u <this file>
-- Run the tests once first. They download the pinned agentic.nvim into .deps/.
local root = vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))) .. "/../../.."
local data = vim.fn.stdpath("data")
vim.g.mapleader = " "
vim.o.termguicolors = true
vim.o.mouse = ""
vim.opt.runtimepath:append({ root, root .. "/.deps/agentic.nvim", data .. "/lazy/kanagawa.nvim", data .. "/site" })
pcall(vim.cmd.colorscheme, "kanagawa")
require("abnormal").setup({ permission = "ask" })
