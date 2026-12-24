# Plugin trials

Neovim 0.12.6 on Linux in tmux 3.8 (200x50), separate config and data directories, omp 19.8.11 started with an overlay that asks before every write and command. The demo project is a small git repository with one JavaScript file. Prompt used for both chat plugins: "In src/login.js add a guard: throw an Error when user is missing. Edit only that file."

| Plugin | Version | Licence | Stars |
|---|---|---|---|
| `carlos-algms/agentic.nvim` | `cbc1fc9` | MIT | 676 |
| `esmuellert/codediff.nvim` | `5e9cbc1` | MIT | 1675 |
| `georgeguimaraes/review.nvim` | `36de4cb` | Apache-2.0 | 190 |
| `ryuichi24/aero.nvim` | `e271253` | MIT | 1 |

## agentic.nvim

- The chat, a list of referenced files and the prompt open beside the code. The current file is attached automatically.
- The approval card for an edit shows the edit input. After "Allow once" the open buffer reloaded and `git diff` showed only the new line.
- A second session started in another git worktree while the first one stayed alive waiting for approval. `session_registry.sessions` listed both.
- `session_registry.list()` and `show_session()` exist but are not part of the documented API. Hooks report prompt submit, updates, permission requests and completion with a stable `session_key`, including for hidden sessions.
- There is no overview of projects, worktrees and session states. Sessions are switched with a picker.

## aero.nvim

- Sidebar, code and agent panel opened as three columns. The sidebar showed the session as working and then waiting for permission.
- The approval card for an edit showed only the word `edit` and the choices. The edit itself was in a folded block.
- After "Allow once" the file had an extra empty line at the end. `write_file` in `lua/aero/acp/requests.lua` splits the content on newlines and keeps the last empty item.
- `:Aero review` showed a file tree and a unified diff.
- `:Aero add` without a path opened a directory browser at the home directory.
- About 38,000 lines of Lua, including kanban, knowledge base, browser and phone companion.

## codediff.nvim

- `:CodeDiff` opened a tab with changed files on the left and a side-by-side diff.
- The first run downloaded a prebuilt library and a file watcher from GitHub.

## review.nvim

Read only, not run. Its README documents comments on diff lines and an `export.on_export(markdown, comments)` callback.

## Chat buffer in our own windows

The agentic.nvim widget was hidden, and its chat and input buffers were opened in two windows created by a test script next to a sidebar. Sending a prompt, streaming, the approval card and answering it with `1` all worked. This is not a documented use of the plugin.

## Closing the terminal while the agent answers

Each run asked omp for 40 lines, killed the terminal process a few seconds into the answer, waited about 15 seconds and attached again.

| Setup | After the terminal was closed | After attaching again |
|---|---|---|
| Neovim server with `nvim --server <socket> --remote-ui` | 0 UIs attached, the answer finished | All 40 lines, window resized from 180 to 100 columns |
| Neovim inside a separate herdr 0.9.5 session | The answer finished | The finished answer was on screen |

tmux was used as the terminal window in these runs, so Neovim inside tmux with a detached client was not measured separately.

`herdr pane report-agent` from outside Neovim set the pane to `working` and then `blocked`, and `herdr agent list` showed it. A pane holds one agent state.

## Not tried

Claude and Codex through these plugins, image paste, session restore, terminals narrower than 200 columns.
