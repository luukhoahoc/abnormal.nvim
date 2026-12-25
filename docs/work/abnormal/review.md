# Review: abnormal.nvim

Builder: Codex, the main session
Reviewer: separate GPT-6 Luna sessions, with no history of the build and a copy of the repository each
Verdict: PASS

The verdict is for commit 2e0bcd0. No reviewer read the later commits. 9eb88a5 changes how the workspace looks, in 13 files under `lua/`, and three specs. e8314b6 changes one message. 149c2f7 and e6f6d3a replace how the browser panel gets its pictures, with a WebSocket client in `lua/abnormal/screencast.lua`. a72a7cc changes the texts for the keys. The others change only `scripts/close_terminal.sh`, `README.md` and files under `docs/`.

## Rounds

| Round | Commit | Scope | Reported | Confirmed | Fixed in |
|---|---|---|---|---|---|
| 1, two reviewers | ad47664 | The core, and the browser | 1 | 1 | 83e2bf7 |
| 2 | 23247ae | The changes since round 1 | 1 | 1 | 2e0bcd0 |
| 3 | 2e0bcd0 | The changes since round 2, ten checks | 0 | 0 | |

## Findings

- Round 1: the selector of a note was wrong for elements in a frame or a shadow root. Fixed, and covered by `scripts/live_notes.lua`.
- Round 2: `state.json` was written even when the lock on it had not been obtained. Fixed.

## Limits

The builder decided which reports were real. Reviewers of rounds 1 and 2 left checks out, and round 2 finished two of nine. The builder ran those checks, so they are not independent. They led to more fixes in acd177e, 83e2bf7, 23247ae and 2e0bcd0:

- unusual file names, renames and line breaks in the Changes panel
- two Neovims overwriting each other's `state.json`
- `bin/abnormal` opened from two terminals at the same time
- Chromium left behind when Neovim ended while a page was opening
- a browser that was killed, a browser that hung at exit, and a missing agent-browser
