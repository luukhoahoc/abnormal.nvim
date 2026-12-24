# ACP permission probe

Script `scripts/acp_probe.py`, one run per row, Linux, omp 19.8.11, `@agentclientprotocol/claude-agent-acp` 0.119.2, `@agentclientprotocol/codex-acp` 2.17.0. The probe client refuses every request it receives. The prompt asks the agent to create `probe.txt` in an empty temporary directory.

The omp user config on this machine has `tools.approvalMode: yolo` and `tools.approval.bash: allow`.

| Run | Requests the client received | File written |
|---|---|---|
| omp, edit tool, client advertises `fs.writeTextFile` | `fs/write_text_file` | no |
| omp, edit tool, no `fs` capability (`PROBE_NO_FS=1`) | none | yes |
| omp, shell tool | none | yes |
| omp, shell tool, `omp --approval-mode=always-ask acp` | none | yes |
| omp, edit tool, no `fs` capability, `--approval-mode=always-ask` | `session/request_permission` | no |
| omp, shell tool, `omp --config=<overlay> acp` | `session/request_permission` | no |
| omp, `session/set_mode plan` | none | no |

The overlay used in the sixth row

```yaml
tools:
  approvalMode: always-ask
  approval:
    bash: prompt
    eval: prompt
    browser: prompt
```

Claude and Codex answered `initialize` and `session/new`, and accepted `session/set_mode` (`default` and `read-only`). Their sessions opened in `bypassPermissions` and `agent-full-access`, inherited from local config. Neither completed a prompt turn in this first run (`Authentication required` for Claude, `Codex turn failed` for Codex). The second run below replaces that result.

## Second run: Claude Code, Codex and agy

Same script with `PROBE_NO_FS=1`. agy 1.6.2 was started with `agy acp`.

- Claude Code ran without a login. `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN` and `ANTHROPIC_MODEL` pointed at a third-party endpoint that accepts the Anthropic Messages API, serving a GPT-6 Luna model. `CLAUDE_CONFIG_DIR` was an empty directory. Anthropic models were not tested.
- The earlier Codex failure came from a missing key variable in the probe's environment.

| Run | Requests the client received | File written |
|---|---|---|
| Claude Code, `default`, edit | `session/request_permission` | no |
| Claude Code, `default`, shell | `session/request_permission` | no |
| Codex, local config (`agent-full-access`), edit prompt | none | yes |
| Codex, `read-only`, edit prompt | `session/request_permission` | no |
| Codex, `read-only`, shell | `session/request_permission` | no |
| Codex, `agent`, shell | none | yes |
| agy, local config (`toolPermission: always-proceed`), edit | none | yes |
| agy, local config, shell | none | yes |
| agy, `plan`, edit prompt | none | no |
| agy, `--gemini-dir` with `toolPermission: request-review`, shell | `session/request_permission` | no |
| agy, `--gemini-dir` with `toolPermission: request-review`, edit | none | yes |
| Same, client advertises `fs.writeTextFile` | none | yes |
| agy, `--gemini-dir` with `request-review` and `permissions.ask: ["write_file(*)"]`, edit | `session/request_permission` | no |
| agy, `--gemini-dir` with `toolPermission: strict`, edit | `session/request_permission` | no |
| agy, `--gemini-dir` with `toolPermission: strict`, shell | `session/request_permission` | no |

Codex used its shell tool for the edit prompts too. agy kept its login with a separate `--gemini-dir`, but its sessions are stored there as well. The probe refuses every request, so finishing a turn after an approval is still untested for these three agents.

## Full access

One edit run and one shell run per agent. No agent sent a permission request, and every run wrote the file.

| Agent | How full access was turned on |
|---|---|
| Claude Code | `session/set_mode bypassPermissions`, empty config directory |
| Codex | `session/set_mode agent-full-access` |
| agy | `agy acp --dangerously-skip-permissions`, over a config set to `strict` |
| omp | `--config` overlay with `approvalMode: yolo` and `bash`, `eval`, `browser` set to `allow` |

## Switching in the middle of a session

`scripts/acp_mode_probe.py` changed the mode of one session three times or more. Claude Code (`default`, `bypassPermissions`, `default`, `auto`) and Codex (`read-only`, `agent-full-access`, `read-only`, `agent-full-access`) followed every change. In the asking modes they sent a permission request and wrote nothing.

omp and agy take the setting when the process starts, so the session moves to another process. `scripts/acp_switch_probe.py` told process A one word, loaded the session in process B, told B a second word, and loaded the session in A again.

| Agent | Before B loads the session | What A knows at the end |
|---|---|---|
| omp | nothing | the first word |
| omp | A sends `session/close` | both words |
| agy | nothing | the first word |
| agy | A sends `session/close` | the first word |
| agy with `--process-per-session` | A sends `session/close` | both words |

For agy, A ran with a `--gemini-dir` that held a strict `settings.json` and links to everything else, so both processes shared one history. This replaces the note above about separate sessions.

## Through the plugin

`scripts/live_permissions.lua` ran four turns in one session: write a file (allowed), write a file (refused), write a file with full access, and write the word from the first turn after asking was turned on again.

| Agent | Asked | Files | Remembered the word |
|---|---|---|---|
| omp | 1, 1, 0, 1 | all but the refused one | yes |
| Codex | 1, 1, 0, 1 | all but the refused one | yes |
| Claude Code, through a third-party endpoint and a GPT-6 Luna model | 1, 1, 0, 1 | all but the refused one | yes |
| agy | 2, 1, 0, 2 | all but the refused one | yes |

agy also asks before it reads a file, which explains the higher numbers.

## Opening a session again

`scripts/live_resume.lua` told each agent a word, had it write a file and run a command, and stopped Neovim. A second Neovim loaded the session with `session/load` and asked for the word.

| Agent | Replayed | Remembered the word |
|---|---|---|
| omp | messages, thoughts, the edit as its full new content, the command with its output | yes |
| Codex | messages, thoughts, commands without their output | yes |
| Claude Code, through a third-party endpoint and a GPT-6 Luna model | messages, the edit as a diff, the command with its output | yes |
| agy | messages, thoughts, the edit as a diff, the command with its output | yes |

All of them also replay the `<environment_info>` text that agentic.nvim adds to the first message, each with other text around it. abnormal.nvim cuts it out.
