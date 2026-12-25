# Verification: abnormal.nvim

AC-14 and AC-15 are judged by the author. AC-15 stays FAIL until then.

| ID | Result | Evidence |
|---|---|---|
| AC-1 | PASS | `evidence/install-run.md`, and spec load in `evidence/final-run.md` |
| AC-2 | PASS | spec layout in `evidence/final-run.md` |
| AC-3 | PASS | spec sidebar in `evidence/final-run.md` |
| AC-4 | PASS | spec sessions in `evidence/final-run.md`, real omp in `evidence/proof-run.md` |
| AC-5 | PASS | spec worktree in `evidence/final-run.md` |
| AC-6 | PASS | spec notify in `evidence/final-run.md` |
| AC-7 | PASS | spec approval and the real runs in `evidence/final-run.md`, agy in `evidence/acp-probe.md` |
| AC-8 | PASS | spec review in `evidence/final-run.md` |
| AC-9 | PASS | spec terminal in `evidence/final-run.md` |
| AC-10 | PASS | spec restore in `evidence/final-run.md`, real agents in `evidence/acp-probe.md` |
| AC-11 | PASS | spec keymaps in `evidence/final-run.md` |
| AC-12 | PASS | `evidence/final-run.md` |
| AC-13 | PASS | `evidence/final-run.md` |
| AC-14 | PASS | The author after trying it: "AC 14 tạm thời tui duyệt UI hiện tại nhé." Screens to compare: `evidence/polish-dark.png` and `evidence/polish-light.png` with `evidence/wireframe-cockpit.png` |
| AC-15 | FAIL | Waiting for the author to build a real feature in the workspace (T17) |
| AC-16 | PASS | spec browser and both terminals in `evidence/final-run.md` |
| AC-17 | PASS | spec annotate in `evidence/final-run.md`, real omp in `evidence/browser-trials.md` |
| AC-18 | PASS | `evidence/browser-trials.md` |
| AC-19 | PASS | `evidence/final-run.md` |
| AC-20 | PASS | spec browser in `evidence/final-run.md`, tmux without passthrough in `evidence/browser-trials.md` |

## Not checked

- An input method for Vietnamese in a real Ghostty window. Its key pattern was only imitated in a pseudo-terminal.
- Claude Code with an Anthropic model.
- SSH, macOS, and pages with constant animation.
- agy on the final version, because its quota had run out.
