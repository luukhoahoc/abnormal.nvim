# Proof run

omp 19.8.11 with the ask-first overlay, Neovim 0.12.6, Ghostty 1.4.0 on a headless display, agentic.nvim `cbc1fc9`. The test project was a small repository with two worktrees, `main` and `greeting`. All input went in as key presses, except opening the second session with `:Abnormal new <dir>`.

## Two sessions, one allowed and one refused

| Step | Files on disk |
|---|---|
| Both sessions wait for an answer | unchanged in both worktrees |
| `3` in `greeting` | unchanged, omp ended its turn and said the write was denied |
| `1` in `main` | `src/login.js` +1, `test/login.test.js` +4 |
| `1` for `npm test`, then the project's tests run again outside omp | 2 pass, 0 fail |

While both were working, the sidebar was used to switch between them five times. Afterwards every absolute path in each session was inside its own worktree.

## Long chat

The chat was filled to more than 2,000 lines and the cursor was placed at line 600. omp then wrote a story and a JavaScript function. Times include `:redraw`.

| Measurement | Result |
|---|---|
| Updates | 247 |
| Median, 95th percentile, slowest | 0.55 ms, 1.79 ms, 5.89 ms |
| Times the view moved | 0 |
| Diff of a 3,000-line file with two changes | 9.87 ms |

An earlier version had one update of 62.8 ms, when the first JavaScript block loaded its highlight query. See the second round below.

`Ctrl-c` stopped omp in the middle of an answer. No omp process was left after quitting Neovim.

## Second round, after the author tried it

Keys were typed one by one into a pseudo-terminal and the screen output was recorded.

| Check | Result |
|---|---|
| `/model`, `/xin` and `@src/lo` | Text stays as typed. Before the fix `/model` became `/odelm` |
| Title bar during one turn | 3 changes, 41 before |
| Sidebar title row during one turn | Out of the ten most changed rows, 40 changes before |
| Session title | omp's own, for example `USER: Fix missing-user login error` |
| Key `2` | The second shell command of the turn ran without a question |
| omp killed with SIGKILL while writing | The chat says so. The next message restarted omp, which still knew a word from before |
| tmux 3.8 and herdr 0.9.5 with the author's configs | Terminal closed in the middle of an answer. After attaching again the answer was complete |
| Copy of the author's tiny-nvim config | Workspace, completion, Enter and titles work |
| kanagawa-lotus | Readable, see `proof-light.png` |

Highlight queries now compile in small parts. Colours matched the whole query on every byte of the five samples.

Longest time Neovim was blocked while loading a language, over three runs on a busy machine: JavaScript 16 ms, Python 16 ms, Bash 19 ms, TSX 22 ms, Rust 31 ms. The whole load takes 0.1 to 0.35 s in the background.

The `/model` fault only appears with a real screen attached, so the automated tests do not cover it.

## Automated tests

`nvim --headless -u NONE -l tests/run.lua` runs six specs against a scripted ACP agent: load, edits, sessions, chat, recovery and workspace. All pass.
