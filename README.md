<div align="center">

<img src="assets/logo.svg" width="128" alt="abnormal.nvim logo: a letter a whose stem is a leaning green cursor">

# abnormal.nvim

**Normal mode was never enough.**

A desktop-style home for coding agents inside Neovim

[![Neovim 0.12+](https://img.shields.io/badge/Neovim-0.12%2B-76946A?style=for-the-badge&logo=neovim&logoColor=DCD7BA&labelColor=2A2A37)](https://neovim.io)
[![Last commit](https://img.shields.io/github/last-commit/luukhoahoc/abnormal.nvim?style=for-the-badge&color=7E9CD8&labelColor=2A2A37)](https://github.com/luukhoahoc/abnormal.nvim/commits/main)
[![License](https://img.shields.io/github/license/luukhoahoc/abnormal.nvim?style=for-the-badge&color=957FB8&labelColor=2A2A37)](LICENSE)

[Features](#-features) ·
[Install](#-installation) ·
[Quick start](#-quick-start) ·
[Keys](#-keys) ·
[Configuration](#-configuration) ·
[Troubleshooting](#-troubleshooting)

English · [Tiếng Việt](README.vi.md)

</div>

<p align="center">
  <a href="https://cdn.jsdelivr.net/gh/LuuKhoaHoc/abnormal.nvim@7dbac4968d22c720ae028ea9628d24880a6150d9/demo/abnormal-en.mp4"><img src="https://raw.githubusercontent.com/LuuKhoaHoc/abnormal.nvim/7dbac4968d22c720ae028ea9628d24880a6150d9/demo/abnormal-en.webp" alt="The plugin's name, Space j n jumping to the session that waits, Claude Code's edit allowed with one key, and 1.1 ms to switch" width="960"></a>
  <br>
  <sub><a href="https://cdn.jsdelivr.net/gh/LuuKhoaHoc/abnormal.nvim@7dbac4968d22c720ae028ea9628d24880a6150d9/demo/abnormal-en.mp4">Watch the 44-second film with sound</a> · music: "Tech Live" by Kevin MacLeod (incompetech.com), <a href="https://creativecommons.org/licenses/by/4.0/">CC BY 4.0</a>, slowed from 124 to 120 BPM and mixed with effects</sub>
</p>

The screens in the film are real: the plugin with Claude Code, Codex and omp on a sample project, all three on one model (`gpt-6-luna`) through [router-mux](https://github.com/LuuKhoaHoc/router-mux). The "before" scene is a drawing. The 1.1 ms is the median of 200 jumps to the session that needs you, timed inside Neovim until the screen is redrawn, without your terminal's own painting (31 Dec 2026, Ryzen 5 5600H).

![Seven sessions on the left, a chat that waits for an answer in the middle, and the changes on the right, with sample data](docs/work/abnormal/evidence/polish-dark.png)

Two agents are working, one has failed, and one is waiting for your answer. Press `Space jn` and you are in the session that needs you.

Run Claude Code, Codex, omp and agy side by side, each in its own git worktree. Answer them, review what they changed, and leave notes on the web page you are building, all from the keyboard.

> [!NOTE]
> This plugin is young, and its options and keys may still change. It is tested on Linux with Ghostty and kitty.

## ✨ Features

- 🗂️ Many sessions at once, grouped by what they need from you: waiting, working, failed or done
- 🌿 A session on any branch, in its own worktree, without touching the files you have open
- ✅ The diff of a change before you allow it, answered with `1`, `2` or `3`
- 🔀 Another agent or another model from the prompt, with `/agent` and `/model`
- 🔍 A panel with every change in the worktree, and a side by side review with comments for the agent
- 🌐 A real web page in a panel. Put a numbered note on a button, and the agent gets the element and a screenshot
- 🪟 Six layouts, and your own as plain data. Every panel is a normal Neovim window
- 🔌 Agents that go on after you close the terminal, and sessions that are still there after a restart
- 🎨 The colours of your colorscheme, light or dark
- 💤 Nothing is loaded until you open it

## 📋 Requirements

- Neovim 0.12 or newer
- git
- At least one agent:

| Agent | What it needs |
|---|---|
| [Claude Code](https://github.com/anthropics/claude-code) | Node.js and a login. The adapter starts through `npx` |
| [Codex](https://github.com/openai/codex) | Node.js and a login. The adapter starts through `npx` |
| [omp](https://github.com/can1357/oh-my-pi) | The `omp` command |
| agy | The `agy` command |

The browser panel also needs [agent-browser](https://github.com/vercel-labs/agent-browser) and a terminal with the kitty graphics protocol and Unicode placeholders, such as [Ghostty](https://ghostty.org) or [kitty](https://sw.kovidgoyal.net/kitty/). Everything else works in any terminal.

## 📦 Installation

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "luukhoahoc/abnormal.nvim",
  cmd = "Abnormal",
  keys = {
    { "<leader>jo", "<Cmd>Abnormal<CR>", desc = "Open or leave abnormal.nvim" },
  },
  opts = {
    agent = "claude", -- or "codex", "omp", "agy"
  },
}
```

The plugins it builds on are installed with it, at the versions it is tested with.

<details>
<summary>From a local clone</summary>

<br>

Use `dir` in place of the name:

```lua
{
  dir = "~/path/to/abnormal.nvim",
  -- the rest as above
}
```

lazy.nvim does not look inside a local folder by itself. Run `:Lazy update abnormal.nvim` once and start Neovim again.

</details>

## 🚀 Quick start

1. Open Neovim in a git project and press `Space jo`.
2. Write what you want and press `Enter`.
3. When the agent asks for something, press `Esc`, then `1`, `2` or `3`.
4. Look at the changes on the right. Press `Space jd` to go there and `c` to comment on a line.
5. Press `Space jo` to go back to your files. The agent goes on, and a message tells you when it needs you.

`Space` stands for your leader key. The workspace opens with the cursor in the prompt, so press `Esc` before a key that starts with `Space`.

## 🎹 Keys

Press `g?` in the workspace to see every key, or `Space jj` to find a session or an action by name.

| Key | Action |
|---|---|
| `Space jo` | Open or leave the workspace |
| `Space jj` | Find a session or an action |
| `Space jn` | Next session that needs you |
| `Space ja` | New session in this worktree |
| `Space jA` | New session with another agent |
| `Space jg` | New session on another branch |
| `Space jM` | Choose the model |
| `Space jm` | Change the permissions |
| `Space jx` | Stop the agent |
| `Space jr` | Review the changes side by side |
| `Space jz` | Zoom this panel, and back |

A key you have already mapped stays yours. Its action is still there as a command, for example `:Abnormal zoom`.

<details>
<summary>Panels and layouts</summary>

<br>

| Key | Action |
|---|---|
| `Space js` | Sessions |
| `Space jc` `Space jp` | Chat, prompt |
| `Space jd` | Changes |
| `Space je` `Space jt` | Code, terminal |
| `Space jb` | Browser |
| `Space j1` to `Space j6` | Cockpit, Focus, Pair, Watch, Build, Web |
| `Space jl` | Next layout |
| `Space jw`, then `Space j7` | Save this arrangement, and use it again |
| `Space jq` | Leave the terminal while the agents go on |

The key of a side panel opens it or goes to it. Pressed inside the panel, it closes it.

</details>

<details>
<summary>In the prompt and the chat</summary>

<br>

| Key | Action |
|---|---|
| `Enter` | Send |
| `Ctrl-j` | New line |
| `/` | Commands of the agent |
| `1` `2` `3` | Answer the agent, in the chat or in an empty prompt |
| `Ctrl-c` | Stop the agent |
| `i` | From the chat to the prompt |
| `Enter` in the chat | Show or hide the details of a step |
| `[[` `]]` | Previous and next turn |

</details>

<details>
<summary>In the sessions panel</summary>

<br>

| Key | Action |
|---|---|
| `Enter` | Open the session |
| `n` | New session in this worktree |
| `w` | New session on another branch |
| `s` | Group by state or by project |
| `x` | Close the session |
| `D` | Delete the worktree. Git refuses while it has uncommitted changes |

</details>

<details>
<summary>In the changes panel</summary>

<br>

| Key | Action |
|---|---|
| `c` | Comment on the line or the selection |
| `Enter` | Open the file at this line |
| `]c` `[c` | Next and previous change |

</details>

<details>
<summary>In the browser panel</summary>

<br>

| Key | Action |
|---|---|
| `o` | Open an address, a local port such as `3000`, or a file |
| `f` | Put a letter on everything you can use, then click it or type into it |
| `a` | Put a note on an element, or on an area selected with `Ctrl-v` |
| `x` | Take the notes off the page |
| `Enter` | Press Enter on the page |
| `J` `K` | Scroll |
| `r` `H` `L` | Reload, back, forward |
| `y` | Copy the command with which an agent or a shell uses the same page |

</details>

### Commands

| Command | Action |
|---|---|
| `:Abnormal` | Open or leave the workspace |
| `:Abnormal open [dir]` | Go to the newest session of a folder, or start one |
| `:Abnormal new [dir]` | Start a session in a folder |
| `:Abnormal add` | Put the current line or the selected lines into the prompt |
| `:Abnormal add file` | Put the file into the prompt |
| `:Abnormal add problems` | Put what the language server and the linters say about the file into the prompt |

These have no key of their own. For example:

```lua
vim.keymap.set({ "n", "x" }, "<leader>as", ":Abnormal add<CR>", { silent = true, desc = "Send to the agent" })
```

## 📖 Usage

### Agents and models

Type `/agent` in the prompt to start a session with another agent, or `/agent codex` to skip the list. It is a new conversation in the same folder, and the one you leave stays in the sessions panel.

`/model` lists the models of the agent, and `/model haiku` starts with a search. The choice counts for this session only, and is still there when you continue it later.

### Permissions

`Space jm` goes through three settings. The bars always show the current one, and it applies from your next message.

| Setting | What the agent does |
|---|---|
| own rules | What its own config says. This is the default, and may already mean full access |
| asks first | Waits for you before it writes a file or runs a command |
| `FULL ACCESS` | Never asks |

If an agent does not confirm the change, your message is not sent. None of this edits the config of an agent. For agy, asking first uses a second settings folder under `stdpath("state")`, with links to the real login and history. To be asked from the start, set `permission = "ask"`.

### Branches

`Space jg` lists your branches, the newest first, with those of remotes as of your last `git fetch`. A branch that is checked out somewhere gets its session there. Any other one gets its own folder next to the project. Type a name that does not exist to create a branch, then pick what it starts from.

Files that git ignores, such as `.env` and `node_modules`, are not copied.

### Review

The changes panel shows what git sees in the worktree of the open session, with new files included. A comment goes into the prompt, and nothing is sent until you send the prompt.

`Space jr` opens the same changes side by side with [codediff.nvim](https://github.com/esmuellert/codediff.nvim) and [review.nvim](https://github.com/georgeguimaraes/review.nvim). There `i` adds a comment, and `q` puts all of them into the prompt and comes back. codediff.nvim downloads a small library from GitHub the first time.

### Browser

![A note on a button and one on an area, and the prompt they add to](docs/work/abnormal/evidence/browser-notes.png)

`Space j6` puts a real page next to the chat. It comes from a hidden Chromium with its own empty profile, and the panel follows it, also when an agent changes the page.

A note adds its number, the element, its selector and your comment to the prompt. The agent also gets a screenshot with the numbers and the command that uses the same page. Text from the page stands between `<page-data>` marks, with a line that tells the agent to treat it as data.

### Closing the terminal

Start the workspace with the `abnormal` command, and the agents go on when the window closes:

```sh
ln -s ~/.local/share/nvim/lazy/abnormal.nvim/bin/abnormal ~/.local/bin/abnormal

abnormal            # this folder
abnormal ~/code/app # another folder
```

Close the window or press `Space jq`, and run `abnormal` again to come back to the same screen. `:qa` ends Neovim and its agents. In tmux and herdr it opens a normal Neovim, because they already keep it running. A Neovim you start yourself, outside of these, ends with its terminal.

### Earlier sessions

Sessions of last time wait under `EARLIER` in the sessions panel, and the newest one of the current folder opens by itself. `Enter` starts the agent of another one, which goes on with the same conversation, worktree and permissions. The 50 newest are listed.

The list is in `stdpath("data")/abnormal/state.json`. It holds folders and titles, never messages.

### Notifications

A session that is out of sight sends a message when it ends or needs you. When Neovim does not have the focus, terminals that support it show a desktop notification. In herdr, its sidebar shows the state of the workspace.

## 🔧 Configuration

You only need to write what you want to change. These are the options you are most likely to want, with their defaults:

```lua
opts = {
  agent = "omp",

  -- "agent" keeps the agent's own rules, "ask" makes it ask before every step, "full" never asks.
  permission = "agent",

  -- Cockpit, Focus, Pair, Watch, Build, Web, or one of yours.
  layout = "Cockpit",
  layouts = {},

  -- Where a new worktree goes. root is the folder of the main worktree.
  worktree_path = function(root, branch)
    return root .. "-" .. branch:gsub("/", "-")
  end,

  -- Extra options for agentic.nvim.
  agentic = {},
}
```

[`lua/abnormal/config.lua`](lua/abnormal/config.lua) has all of them.

<details>
<summary>Different permissions for one agent</summary>

<br>

```lua
opts = {
  permission = "ask",
  agents = {
    omp = { permission = "full" },
  },
}
```

</details>

<details>
<summary>Another agent</summary>

<br>

Any agent that speaks the [Agent Client Protocol](https://agentclientprotocol.com) needs a command, and how to switch its permissions. `args` replaces the arguments, and `mode` is a session mode of the agent.

```lua
opts = {
  agents = {
    my_agent = {
      command = "my-agent",
      args = { "acp" },
      permissions = {
        agent = {},
        ask = { mode = "default" },
        full = { args = { "acp", "--yes" } },
      },
    },
  },
}
```

Leave out a setting that the agent does not have, but keep `agent = {}`.

</details>

<details>
<summary>Your own layout</summary>

<br>

A layout is a tree of rows and columns. Yours take the keys `Space j8` and up, and one with the name of a built-in layout replaces it.

```lua
opts = {
  layout = "Review",
  layouts = {
    {
      name = "Review",
      -- size is a number of cells, or a share when it is below 1. min hides a panel on narrower screens.
      tree = { "row", { "changes", min = 100 }, { "col", { "chat" }, { "prompt", size = 5 }, size = 0.4 } },
    },
  },
}
```

Panels that do not fit a narrow terminal come back when it grows. The panels are `sessions`, `chat`, `prompt`, `changes`, `code`, `terminal`, `browser` and `blank`.

</details>

<details>
<summary>tmux and herdr</summary>

<br>

The browser panel needs these:

| Inside | Setting |
|---|---|
| tmux | `set -g allow-passthrough on` and `set -g focus-events on` |
| herdr | `kitty_graphics = true` under `[terminal]` |

</details>

### Colours

Every colour comes from your colorscheme and changes with it. The workspace adjusts its own labels until they are easy to read.

![The same sample data with a light colorscheme](docs/work/abnormal/evidence/polish-light.png)

## 🩹 Troubleshooting

<details>
<summary>The keys that start with Space write text</summary>

<br>

You are still in the prompt. Press `Esc` first. In the terminal panel press `Ctrl-\` and then `Ctrl-n`.

</details>

<details>
<summary>Claude Code says "Authentication required"</summary>

<br>

Claude Code is not logged in. Run `claude auth login` in a terminal, then send the message again.

</details>

<details>
<summary>The menu of commands covers the prompt</summary>

<br>

noice.nvim draws that menu itself and always puts it below the cursor. Give it back to Neovim, which opens it above the prompt:

```lua
{ "folke/noice.nvim", opts = { popupmenu = { enabled = false } } }
```

</details>

<details>
<summary>An agent is not in the list of <code>/agent</code></summary>

<br>

The list has the agents whose command Neovim can find. For Claude Code and Codex that is `npx`. Check it with `:echo executable("npx")`, which prints `1` when it is there.

</details>

<details>
<summary>The browser panel stays empty</summary>

<br>

The panel says what is missing. Install the browser with `npm install -g agent-browser && agent-browser install`. In tmux and herdr, also check the settings [above](#-configuration).

</details>

## 🤝 Contributing

Bug reports and pull requests are welcome. Please add a test that fails without your change.

```sh
git clone https://github.com/luukhoahoc/abnormal.nvim && cd abnormal.nvim

nvim --headless -u NONE -l tests/run.lua         # every test
nvim --headless -u NONE -l tests/run.lua layout  # tests/layout_spec.lua
nvim -u docs/work/abnormal/try.lua               # try it without your own config
```

The tests need Python 3 for the agent they talk to. The first run downloads agentic.nvim, which the last command needs too.

<details>
<summary>Design notes and trials</summary>

<br>

- [Brief](docs/work/abnormal/brief.md) and [spec](docs/work/abnormal/spec.md), in Vietnamese
- [Wireframe](docs/work/abnormal/wireframe.lua) with sample data. Run it with `nvim -u`
- [Installation](docs/work/abnormal/evidence/install-run.md), [plugins](docs/work/abnormal/evidence/plugin-trials.md) and [browser panel](docs/work/abnormal/evidence/browser-trials.md)
- [What agents do with permissions over ACP](docs/work/abnormal/evidence/acp-probe.md)

</details>

## 💛 Acknowledgements

abnormal.nvim adds the workspace. Much of the work inside it is done by:

- [agentic.nvim](https://github.com/carlos-algms/agentic.nvim), which talks to the agents
- [codediff.nvim](https://github.com/esmuellert/codediff.nvim) and [review.nvim](https://github.com/georgeguimaraes/review.nvim), for the side by side review
- [tiny-term.nvim](https://github.com/jellydn/tiny-term.nvim), for the terminal panel
- [mini.pick](https://github.com/nvim-mini/mini.pick), for lists
- [agent-browser](https://github.com/vercel-labs/agent-browser), for the page in the browser panel

## 📄 License

[MIT](LICENSE)
