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

Switching modes in the middle of a session was not tested.
