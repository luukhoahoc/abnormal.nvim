# Taking events from agentic.nvim

agentic.nvim `cbc1fc9`, omp 19.8.11 with the ask-first overlay from `acp-probe.md`, Neovim 0.12.6 running headless with no chat window open. Test repositories were two git worktrees of a small demo project.

## What the public hooks leave out

- `on_session_update` does not fire for `tool_call` and `tool_call_update`. Those go to separate handlers.
- Hooks are silent while an old session is replayed.

`SessionManager:_build_handlers` returns the handlers for every event, live and replayed. The trial wrapped that one function and called the original handlers as usual. It is private, so the version must be pinned.

## Results

| Trial | Result |
|---|---|
| Two hidden sessions in two worktrees at once | Both finished. Only the worktree of the first one changed |
| Approve from code with `permission_manager:resolve` while hidden | The edit and a shell command both ran after the answer |
| Send a screenshot with `file_list:add` | omp named the button with note 1 and read the red error text |
| omp runs the shared `agent-browser` command | The click showed the error on the page, and omp read it back. Each command asked first |
| Load an old session from its own worktree | User message and tool calls were replayed |
| Load it from another directory | `Internal error`. agentic.nvim sends `getcwd()` when loading |

## Edits from omp have no diff

The edit tool call carried a JSON body instead of an ACP diff:

```text
@@:open src/login.js
@@:find
  const user = await findUser(input.email)
@@:rep
  const user = await findUser(input.email)
  if (!user) {
    throw new Error('User not found')
  }
```

It arrives before the permission request, so it can be turned into a diff for the approval card.

## Claude and Codex

Run again with `scripts/acp_probe.py`. Claude still answered `Authentication required` and Codex `Codex turn failed`.
