# Final run

Commit e95e5b9 for the automated tests, 9eb88a5 for the screenshots, c5596ae for the rest unless a section or a row names another one. Linux, Neovim 0.12.6, Ghostty 1.4.0 and kitty 0.51.1 on a headless display, tmux 3.8, herdr 0.9.5, agent-browser 0.45.1.

## Automated tests

`nvim --headless -u NONE -l tests/run.lua` passed all 19 specs: add, annotate, approval, browser, chat, edits, keymaps, layout, load, notify, recovery, restore, review, sessions, sidebar, terminal, theme, workspace, worktree. They use a scripted ACP agent and a scripted agent-browser.

## Closing the terminal

`scripts/close_terminal.sh` closes a real terminal while the agent answers, waits for the end of the turn, opens a new terminal and looks for the last line on the screen.

| Agent | Terminal | Commit | `bin/abnormal` alone | tmux | herdr |
|---|---|---|---|---|---|
| Scripted, with a page in the browser panel | Ghostty | e6f6d3a | ok | ok | ok |
| Scripted, with a page in the browser panel | kitty | e6f6d3a | ok | ok | ok |
| omp | Ghostty | c5596ae | ok | ok | ok |

In the runs with a page, it was on screen before and after, and the 18 processes of the browser ended with Neovim.

Commit a72a7cc failed once in herdr with Ghostty: the panel stayed empty after coming back. Eight more runs in herdr did not repeat it, so the cause is likely but not proven: the page was drawn before herdr passed images on to the new terminal. e6f6d3a draws it a second time after 300 ms, and passed 13 runs in a row in herdr with Ghostty.

## Screens

Ghostty with sample sessions. The colorscheme has no background of its own here, so the tone of the panels comes from the terminal.

![kanagawa, dark](polish-dark.png)

![kanagawa-lotus, light](polish-light.png)

Cockpit, Focus, Pair, Watch, Build, Web, the palette, the key list and a terminal of 99 columns were looked at too.

## Keys

Commit e8314b6, in a copy of the author's config with which-key: every key after Space j did its action in Normal mode, except for the stop, detach, new worktree and choose agent keys, which were not pressed. a72a7cc changes only what the statusline and which-key say about them.

## Selectors of page notes

`scripts/live_notes.lua` marks five elements of a real page with agent-browser and checks the selector of each: two sibling buttons, an element with an id, a button in a shadow root and a button in a frame. All five were right, on c5596ae and again on the code of 149c2f7.

## Permissions

`scripts/live_permissions.lua` ran four turns in one session: a write that was allowed, a write that was refused, a write with full access, and a write after asking was turned on again.

| Agent | Asked | Files | Remembered the first turn |
|---|---|---|---|
| omp | 1, 1, 0, 1 | all but the refused one | yes |
| Codex | 1, 1, 0, 1 | all but the refused one | yes |
| Claude Code (commit 0069966), through a third-party endpoint and a GPT-6 Luna model | 1, 1, 0, 1 | all but the refused one | yes |

The code for permissions is the same in both commits and in e6f6d3a. agy was out of quota. Its earlier run is in `acp-probe.md`.

## State in herdr

Commit 2e0bcd0. The code that reports to herdr has not changed since. Two omp sessions in one Neovim, in a separate herdr session. The state comes from `herdr pane get`.

| Sessions | herdr shows |
|---|---|
| one, idle | idle |
| working | working |
| waiting for an answer | blocked |
| waiting, working | blocked |
| working, working | working |
| done, done | idle |
| Neovim closed | unknown, the agent name is gone |
