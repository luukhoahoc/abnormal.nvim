# abnormal.nvim

> Normal mode was never enough.

A desktop-style home for coding agents inside Neovim. Run several sessions, answer them, review their changes, and leave notes on the web page you are building, all without touching the mouse. Layouts are yours to rearrange, and agents keep working when the terminal closes. It combines existing plugins and adds the shell that ties them together.

**Status: early proof.** One layout works with one agent, [omp](https://github.com/can1357/oh-my-pi): parallel sessions in git worktrees, a live chat, diffs before you approve, and a panel with the changes. The rest of this page describes where it is going.

![A real session with omp waiting for approval](docs/work/abnormal/evidence/proof-ask.png)

Try it in any git project. The first command downloads the pinned agentic.nvim and runs the tests. The second leaves your own Neovim config alone.

```sh
nvim --headless -u NONE -l tests/run.lua
nvim -u /path/to/abnormal.nvim/docs/work/abnormal/try.lua
```

`Space jo` opens and leaves the workspace. `Enter` sends, `Ctrl-j` starts a new line, `1` `2` `3` answer the agent, and `:Abnormal new <dir>` starts another session.

## Wireframe

![Wireframe with sessions, chat and changes](docs/work/abnormal/evidence/wireframe-cockpit.png)

![Web layout with a note on the sign-in button](docs/work/abnormal/evidence/wireframe-web.png)

Try the wireframe. The sessions and chat are sample data and no agent starts. The browser panel is real and opens a sample page in a hidden Chromium.

```sh
nvim -u docs/work/abnormal/wireframe.lua
```

Press `Space j6` for the Web layout and `Space jj` for every action. In the browser panel, `a` puts a note on an element, `Ctrl-v` then `a` puts one on an area, and `f` clicks or types.

## Terminal

Use [Ghostty](https://ghostty.org) or [kitty](https://sw.kovidgoyal.net/kitty/). The browser panel needs a terminal that supports the kitty graphics protocol with Unicode placeholders, and [agent-browser](https://github.com/vercel-labs/agent-browser). Everything else works in any terminal. Only Ghostty has been tested so far.

| Inside | Setting |
|---|---|
| tmux | `set -g allow-passthrough on` and `set -g focus-events on` |
| herdr | `kitty_graphics = true` under `[terminal]` |

## Design

- [Brief](docs/work/abnormal/brief.md) (Vietnamese)
- [Spec and acceptance criteria](docs/work/abnormal/spec.md) (Vietnamese)
- [Plugin trials](docs/work/abnormal/evidence/plugin-trials.md)
- [Browser panel trials](docs/work/abnormal/evidence/browser-trials.md)
- [What agents do with permissions over ACP](docs/work/abnormal/evidence/acp-probe.md)

## License

[MIT](LICENSE)
