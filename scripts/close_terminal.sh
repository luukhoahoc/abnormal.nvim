#!/bin/bash
# Closes a real terminal while an agent answers, and checks that the answer is complete after coming back.
# Usage: scripts/close_terminal.sh [agent]
#
# Runs three times: with bin/abnormal alone, in tmux and in herdr. Without an agent it uses the fake one of the tests.
# TERMINAL_COMMAND starts the terminal, for example "kitty". It must stay in the foreground.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
agent=${1:-fake}
terminal=${TERMINAL_COMMAND:-ghostty --gtk-single-instance=false --confirm-close-surface=false -e}
work=$(mktemp -d)
name=abnormal-close-$$
socket=$work/nvim.sock
unset TMUX HERDR_ENV HERDR_PANE_ID NVIM

prompt="count line 600"
expected=line-600
if [ "$agent" != fake ]; then
  prompt="Run this shell command in the foreground: sleep 12; echo finished. Then answer with one word, the output in capitals."
  expected=FINISHED
fi

mkdir -p "$work/config/$name"
cat >"$work/config/$name/init.lua" <<EOF
vim.opt.runtimepath:append({ "$root", "$root/.deps/agentic.nvim" })
vim.g.mapleader = " "
vim.fn.serverstart("$socket")
require("abnormal").setup({
  agent = "$agent",
  permission = "full",
  agents = { fake = { command = "python3", args = { "$root/tests/fake_agent.py" }, permissions = { full = {} } } },
})
EOF

clean_up() {
  nvim --headless --server "$socket" --remote-expr 'execute("qall!")' >/dev/null 2>&1 || true
  [ -z "${terminal_pid:-}" ] || kill "$terminal_pid" 2>/dev/null || true
  tmux -L "$name" kill-server 2>/dev/null || true
  herdr session stop "$name" >/dev/null 2>&1 || true
  herdr session delete "$name" >/dev/null 2>&1 || true
}
trap clean_up EXIT

fail() {
  echo "FAILED $1: $2"
  exit 1
}

ask() {
  nvim --headless --server "$socket" --remote-expr "luaeval('$1')" 2>/dev/null || true
}

# Waits up to 60 seconds until a Lua expression gives the wanted text.
wait_for() {
  for _ in $(seq 1 300); do
    [ "$(ask "$2")" = "$3" ] && return
    sleep 0.2
  done
  fail "$1" "$2 is $(ask "$2"), not $3"
}

open_terminal() {
  # shellcheck disable=SC2086
  $terminal "$@" >/dev/null 2>&1 &
  terminal_pid=$!
}

close_terminal() {
  # It has closed by itself when Neovim ended.
  kill "$terminal_pid" 2>/dev/null || true
  wait "$terminal_pid" 2>/dev/null || true
}

state='require([[abnormal.view]]).current.state'
answer='(function() local b = require([[abnormal.view]]).current.blocks; return vim.trim(table.concat(b[#b].lines or {}, [[ ]])):match([[%S+$]]) end)()'
# The last line of the answer has to be visible, not only stored.
on_screen="(function() for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do if vim.w[win].abnormal_panel == [[chat]] then return vim.api.nvim_win_call(win, function() return table.concat(vim.fn.getline([[w0]], [[w\$]]), [[ ]]):find([[$expected]], 1, true) ~= nil end) end end end)()"

# try <case> <command that opens the terminal>...
try() {
  local case=$1
  shift
  # A folder of its own, so that no answer of another case is on screen.
  git init -q "$work/$case"
  printf '#!/bin/sh\nXDG_CONFIG_HOME=%s NVIM_APPNAME=%s exec %s %s\n' "$work/config" "$name" "$root/bin/abnormal" "$work/$case" >"$work/open"
  chmod +x "$work/open"
  open_terminal "$@"
  if [ "$case" = herdr ]; then
    sleep 3
    herdr --session "$name" pane run "$(herdr --session "$name" pane list | grep -o '"pane_id":"[^"]*"' | head -1 | cut -d'"' -f4)" "$work/open" >/dev/null
  fi
  wait_for "$case" "$state" idle
  ask "require([[abnormal.agents]]).send(require([[abnormal.view]]).current, [[$prompt]])" >/dev/null
  sleep 2
  wait_for "$case" "$state" working
  close_terminal
  [ "$(ask "$state")" = working ] || fail "$case" "the agent stopped when the terminal closed"
  wait_for "$case" "$state" done
  [ "$(ask "$answer")" = "$expected" ] || fail "$case" "the answer ends with $(ask "$answer")"
  open_terminal "$@"
  wait_for "$case" "$on_screen" true
  sleep 2
  [ -z "${ON_REOPEN:-}" ] || sh -c "$ON_REOPEN" "$case"
  echo "ok $case: $agent finished without a terminal, and the answer is there after coming back"
  ask 'vim.schedule(function() vim.cmd([[qall!]]) end)' >/dev/null
  sleep 1
  close_terminal
}

try server "$work/open"
if command -v tmux >/dev/null; then
  try tmux tmux -L "$name" new-session -A -s main "$work/open"
fi
if command -v herdr >/dev/null; then
  try herdr herdr --session "$name"
fi
