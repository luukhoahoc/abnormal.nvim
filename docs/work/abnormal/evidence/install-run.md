# Installation trial

A copy of the author's own config, which is based on [tiny-nvim](https://github.com/jellydn/tiny-nvim), with its 50 or so plugins. Linux, Neovim 0.12.6, Ghostty 1.4.0 on a headless display. Config, data, state and cache were separate folders, and the only change to the config was one new spec file.

## Installing

| Spec | Steps until everything is installed |
|---|---|
| A git address | One start of Neovim. Tried with a `file://` address of this repository |
| `dir = ...` | One start does not install the other plugins, because lazy.nvim reads `lazy.lua` of a local folder only during an install or update. `:Lazy update abnormal.nvim` and one more start do |

Both ended with agentic.nvim `cbc1fc9`, codediff.nvim `5e9cbc1` and review.nvim `36de4cb`, the pinned commits. tiny-term.nvim and mini.pick were already there and stayed as they were.

Three seconds after a start, `package.loaded` held no module of abnormal, agentic, codediff or review, while `Space jo` was mapped.

## Using it

omp fixed a crash in a sample project, with every step approved by key, and the tests of the project passed. Then the side by side review, the terminal, the action list and the Web layout were opened with their keys. `:messages` was empty at the end.

![kanagawa-wave](install-dark.png)

![kanagawa-lotus](install-light.png)

The colorscheme was changed while the session was open.
