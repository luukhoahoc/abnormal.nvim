#!/bin/bash
# Closes a real terminal while an agent answers, and checks that the answer is complete after coming back.
# Usage: scripts/close_terminal.sh [agent]
#
# Runs three times: with bin/abnormal alone, in tmux and in herdr. Without an agent it uses the fake one of the tests.
# TERMINAL_COMMAND starts the terminal, for example "kitty". It must stay in the foreground.
# SCREENSHOT is a command that writes the screen to the file in its last argument, for example "grim". With it the
# browser panel is checked too: its page must be on screen before and after, and its processes must end with Neovim.
# That needs agent-browser and ImageMagick.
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

# Terminals that forward images need to be told so.
printf 'set -g allow-passthrough on\nset -g focus-events on\n' >"$work/tmux.conf"
printf 'onboarding = false\n[terminal]\nkitty_graphics = true\n' >"$work/herdr.toml"
export HERDR_CONFIG_PATH=$work/herdr.toml
page_colour='#12ab34'
printf '<title>colour</title><body style="background: %s">' "$page_colour" >"$work/page.html"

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

# Waits up to 20 seconds until the colour of the page covers more than a fifth of the screen.
wait_for_page() {
  local share=0
  for _ in $(seq 1 40); do
    $SCREENSHOT "$work/screen.png"
    share=$(magick "$work/screen.png" -fill black +opaque "$page_colour" -fill white -opaque "$page_colour" -colorspace gray -format '%[fx:round(100*mean)]' info:)
    [ "$share" -gt 20 ] && return
    sleep 0.5
  done
  fail "$1" "the page covers $share% of the screen $2"
}

# The process and everything it started.
family() {
  local child
  echo "$1"
  for child in $(pgrep -P "$1"); do
    family "$child"
  done
}

state='require([[abnormal.view]]).current.state'
answer='(function() local b = require([[abnormal.view]]).current.blocks; return vim.trim(table.concat(b[#b].lines or {}, [[ ]])):match([[%S+$]]) end)()'
# The last line of the answer has to be visible, not only stored.
on_screen="(function() for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do if vim.w[win].abnormal_panel == [[chat]] then return vim.api.nvim_win_call(win, function() return table.concat(vim.fn.getline([[w0]], [[w\$]]), [[ ]]):find([[$expected]], 1, true) ~= nil end) end end end)()"

# How many terminals show the case. Neovim itself only knows this when nothing sits between it and the terminal.
terminals() {
  case $1 in
    server) ask '#vim.api.nvim_list_uis()' ;;
    tmux) tmux -L "$name" list-clients 2>/dev/null | wc -l ;;
    # kitty also starts helpers of its own.
    herdr) pgrep -cP "$terminal_pid" -f "herdr --session $name" || true ;;
  esac
}

# Waits up to 20 seconds.
wait_for_terminals() {
  for _ in $(seq 1 100); do
    [ "$(terminals "$1")" = "$2" ] && return
    sleep 0.2
  done
  fail "$1" "$(terminals "$1") terminals are attached, not $2"
}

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
  if [ -n "${SCREENSHOT:-}" ]; then
    ask 'require([[abnormal.view]]).use_layout(6)' >/dev/null
    ask "require([[abnormal.browser]]).open([[$work/page.html]], [[/]])" >/dev/null
    wait_for_page "$case" "at first"
  fi
  ask "require([[abnormal.agents]]).send(require([[abnormal.view]]).current, [[$prompt]])" >/dev/null
  sleep 2
  wait_for "$case" "$state" working
  close_terminal
  wait_for_terminals "$case" 0
  [ "$(ask "$state")" = working ] || fail "$case" "the agent stopped when the terminal closed"
  wait_for "$case" "$state" done
  [ "$(ask "$answer")" = "$expected" ] || fail "$case" "the answer ends with $(ask "$answer")"
  open_terminal "$@"
  wait_for_terminals "$case" 1
  wait_for "$case" "$on_screen" true
  echo "ok $case: $agent finished without a terminal, and the answer is there after coming back"
  local browser=
  if [ -n "${SCREENSHOT:-}" ]; then
    wait_for_page "$case" "after coming back"
    browser=$(family "$(ask 'vim.fn.readfile(vim.fn.stdpath([[run]]) .. [[/abnormal/abnormal-]] .. vim.uv.os_getpid() .. [[.pid]])[1]')")
  fi
  [ -z "${ON_REOPEN:-}" ] || sh -c "$ON_REOPEN" "$case"
  ask 'vim.schedule(function() vim.cmd([[qall!]]) end)' >/dev/null
  sleep 2
  [ -z "$(ask 1)" ] || fail "$case" "Neovim is still running"
  if [ -n "$browser" ]; then
    # shellcheck disable=SC2086
    [ -z "$(ps -o pid= -p "$(echo $browser | tr ' ' ,)")" ] || fail "$case" "the browser is still running"
    echo "ok $case: the page was there before and after, and its $(echo "$browser" | wc -l) processes ended with Neovim"
  fi
  close_terminal
}

try server "$work/open"
if command -v tmux >/dev/null; then
  try tmux tmux -L "$name" -f "$work/tmux.conf" new-session -A -s main "$work/open"
fi
if command -v herdr >/dev/null; then
  try herdr herdr --session "$name"
fi
