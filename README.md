# abnormal.nvim

> Normal mode was never enough.

A desktop-style home for coding agents inside Neovim. Run several sessions, answer them, review their changes, and leave notes on the web page you are building, all without touching the mouse. Layouts are yours to rearrange, and agents keep working when the terminal closes. It combines existing plugins and adds the shell that ties them together.

**Status: early.** It works with [omp](https://github.com/can1357/oh-my-pi), Claude Code, Codex and agy: parallel sessions in git worktrees, a live chat, diffs before you approve, six layouts, a shell per worktree, a panel with the changes, and a real web page to put notes on.

![Six sessions, a chat that waits for an answer, and the changes, with sample data](docs/work/abnormal/evidence/polish-dark.png)

## Install

You need Neovim 0.12, git and at least one agent. Clone this repository and add one spec to [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
return {
  dir = "~/path/to/abnormal.nvim",
  cmd = "Abnormal",
  keys = { { "<leader>jo", "<Cmd>Abnormal<CR>", desc = "Open or leave abnormal.nvim" } },
  opts = {},
}
```

lazy.nvim does not look inside a local folder by itself, so run this once and start Neovim again. It then installs the plugins this one builds on.

```vim
:Lazy update abnormal.nvim
```

Open a git project and press `Space jo`. Nothing of the workspace is loaded before that.

To look at it without touching your config, run these in the repository. The first one downloads the pinned agentic.nvim and runs the tests. The second also works from any other project, with the full path.

```sh
nvim --headless -u NONE -l tests/run.lua
nvim -u docs/work/abnormal/try.lua
```

## Keys

The keys that start with `Space` work in ABNORMAL mode, the name of Normal mode in the workspace. It opens with the cursor in the prompt, ready to write, so press `Esc` first. In the terminal panel press `Ctrl-\` and `Ctrl-n`.

| Key | Does |
|---|---|
| `Space jo` | Open or leave the workspace |
| `Space jj` | Find a session or any action by name |
| `Space jn` | Go to the next session that needs you |
| `Enter`, `Ctrl-j` | Send the prompt, start a new line |
| `1` `2` `3` | Answer the agent |
| `Space ja`, `Space jg` | New session here, new session on another branch |
| `Space jq` | Leave the terminal while agents go on |
| `g?` | Every key |

`Space` stands for your leader key. A key you have already mapped stays yours, and the action is still there as a command, for example `:Abnormal zoom`. In the sessions panel, `s` groups by project, `x` closes a session and `D` deletes its worktree. Git refuses that while the worktree has uncommitted changes.

`Space jg` lists your branches, the newest first, with those of remotes as of your last `git fetch`. A branch that is checked out somewhere gets its session there. Any other one gets its own folder next to the project, and `worktree_path` in the options changes where. Type a name that does not exist to create a branch, then pick what it starts from. Files that git ignores, such as `.env` and `node_modules`, are not copied.

## Closing the terminal

Start the workspace with `bin/abnormal` from this repository, for example through a link in your `PATH`:

```sh
ln -s /path/to/abnormal.nvim/bin/abnormal ~/.local/bin/abnormal
abnormal            # this folder
abnormal ~/code/app # another folder
```

Outside tmux and herdr it runs Neovim as a server in the background. Close the window, or press `Space jq`, and the agents go on. Run `abnormal` again to come back to the same screen. `:qa` ends the server and its agents. In tmux and herdr it opens a normal Neovim, because they already keep it running. The statusline says which one applies. A Neovim you started yourself, outside of these, ends with its terminal.

## Sessions of last time

Close Neovim and your sessions wait under `EARLIER` in the sessions panel. The newest one of the current folder opens by itself. `Enter` opens another one: its agent starts, sends the conversation again and goes on in the same worktree with the same permissions. Only the 50 newest are listed. `x` takes a session off the list, and the agent still keeps its conversation.

The list is in `stdpath("data")/abnormal/state.json`. It holds folders and titles, never messages.

## Changes and review

The changes panel shows what git sees in the worktree of the open session, with new files included. `]c` and `[c` move between changes, `Enter` opens the file at that line, and `c` puts a comment on a line or a selection into the prompt. Nothing is sent until you send the prompt.

From any file, `:Abnormal add` puts the current line or the selected lines into the prompt and takes you there. `:Abnormal add file` adds the file, and `:Abnormal add problems` adds what the language server and the linters say about it. These have no key of their own:

```lua
vim.keymap.set({ "n", "x" }, "<leader>as", ":Abnormal add<CR>", { silent = true })
```

`Space jr` opens the same changes side by side with [codediff.nvim](https://github.com/esmuellert/codediff.nvim) and [review.nvim](https://github.com/georgeguimaraes/review.nvim). There `i` adds a comment, and `q` puts all of them into the prompt and comes back. codediff.nvim downloads a small library from GitHub the first time.

## Browser

`Space jb` opens the browser panel, and `Space j6` puts it next to the chat. It shows a real page from a hidden Chromium that [agent-browser](https://github.com/vercel-labs/agent-browser) runs with its own empty profile.

| Key | Does |
|---|---|
| `o` | Open an address, a local port such as `3000`, or a file |
| `f` | Put a letter on everything you can use, then click it or type into it |
| `a` | Put a numbered note on an element. After selecting an area with `Ctrl-v`, put it on the area |
| `x` | Take the notes off the page |
| `Enter` | Press Enter on the page |
| `J` `K` | Scroll |
| `r` `H` `L` | Reload, back, forward |
| `y` | Copy the command with which an agent or a shell uses the same page |

The panel follows the page, also when an agent changes it. Chromium ends together with Neovim.

A note adds its number, the element, its selector and your comment to the prompt. The agent also gets a screenshot with the numbers and the command that uses the same page. Text from the page stands between `<page-data>` marks, with a line that tells the agent to treat it as data. Nothing is sent until you send the prompt, and then the notes leave the page.

![A note on a button and one on an area](docs/work/abnormal/evidence/browser-notes.png)

## Notifications

A session that is out of sight sends a message when it ends or needs you. Without focus, terminals that support it show a desktop notification. In herdr, its sidebar shows the state of the workspace.

## Agents and permissions

`Space jA` starts a session with another agent. omp and agy must be installed. Claude Code and Codex start through `npx`, which downloads their ACP adapters the first time, and use the login or the environment variables you already have.

`Space jm` goes through three settings. The bars always show the current one, and it applies from your next message.

| Setting | What the agent does |
|---|---|
| own rules | What its own config says. This is the default, and may already mean full access |
| asks first | Waits for you before it writes a file or runs a command |
| `FULL ACCESS` | Never asks |

If an agent does not confirm the change, your message is not sent. None of this edits the config of an agent. The conversation continues in the same session. For agy, asking first uses a second settings folder under `stdpath("state")`, with links to the real login and history.

```lua
require("abnormal").setup({
  agent = "codex",
  permission = "ask",
  agents = { omp = { permission = "full" } }, -- one agent can differ
})
```

Another ACP agent needs a command and how it switches. See `lua/abnormal/config.lua`.

## Layouts

| Key | Does |
|---|---|
| `Space j1` to `j6` | Cockpit, Focus, Pair, Watch (up to three chats), Build, Web |
| `Space j7` | The layout you saved |
| `Space jl` | The next layout |
| `Space js` `jd` `je` `jt` `jb` | Open, go to or close sessions, changes, code, terminal, browser |
| `Space jc` `jp` | Go to the chat or the prompt |
| `Space jz` | Zoom one panel, and go back |
| `Space jw` | Save the arrangement on screen |

Every panel is a normal window, so `Ctrl-w` moves and resizes it. Panels that do not fit a narrow terminal come back when it grows. A file opened from any panel lands in the code window. Your own layouts are plain data and take the keys `Space j8` and up:

```lua
require("abnormal").setup({
  layout = "Review", -- the one to start with
  layouts = {
    {
      name = "Review",
      -- size is a number of cells, or a share when it is below 1. min hides a panel on narrower screens.
      tree = { "row", { "changes", min = 100 }, { "col", { "chat" }, { "prompt", size = 5 }, size = 0.4 } },
    },
  },
})
```

## Colours

Every colour comes from your colorscheme, light or dark, and changes with it. The workspace adjusts its own labels until they are easy to read. If your colorscheme is transparent, the panels take their tone from the background of the terminal.

![The same sample data with a light colorscheme](docs/work/abnormal/evidence/polish-light.png)

## Terminal

Use [Ghostty](https://ghostty.org) or [kitty](https://sw.kovidgoyal.net/kitty/). The browser panel needs a terminal that supports the kitty graphics protocol with Unicode placeholders, and [agent-browser](https://github.com/vercel-labs/agent-browser). Everything else works in any terminal.

| Inside | Setting |
|---|---|
| tmux | `set -g allow-passthrough on` and `set -g focus-events on` |
| herdr | `kitty_graphics = true` under `[terminal]` |

## Design

- [Brief](docs/work/abnormal/brief.md) (Vietnamese)
- [Spec and acceptance criteria](docs/work/abnormal/spec.md) (Vietnamese)
- [Wireframe](docs/work/abnormal/wireframe.lua), with sample data. Run it with `nvim -u`
- [Installation trial](docs/work/abnormal/evidence/install-run.md)
- [Plugin trials](docs/work/abnormal/evidence/plugin-trials.md)
- [Browser panel trials](docs/work/abnormal/evidence/browser-trials.md)
- [What agents do with permissions over ACP](docs/work/abnormal/evidence/acp-probe.md)

## License

[MIT](LICENSE)
