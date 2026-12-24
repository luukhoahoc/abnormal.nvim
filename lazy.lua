-- Read by lazy.nvim: installing abnormal.nvim also installs the plugins it builds on.
return {
  -- Pinned: agents.lua uses functions that agentic.nvim does not promise to keep.
  { "carlos-algms/agentic.nvim", commit = "cbc1fc9", lazy = true },
  { "esmuellert/codediff.nvim", commit = "5e9cbc1", lazy = true },
  { "georgeguimaraes/review.nvim", commit = "36de4cb", lazy = true, dependencies = { "MunifTanjim/nui.nvim" } },
  { "jellydn/tiny-term.nvim", lazy = true },
  { "nvim-mini/mini.pick", lazy = true },
}
