# Browser panel trials

## The panel of the plugin

`SCREENSHOT=grim scripts/close_terminal.sh` opened a page of one colour in the panel, closed the terminal while the fake agent answered, opened a new terminal, and measured the colour on the screen each time. Then it quit Neovim and looked for the processes of the browser.

| Terminal | `bin/abnormal` alone | tmux 3.8 | herdr 0.9.5 |
|---|---|---|---|
| Ghostty 1.4.0 | page before and after, 18 processes ended | same | same |
| kitty 0.51.1 | same | same | same |

The first run failed in tmux. When a terminal is closed and another one attaches, tmux 3.8 sends Neovim no event at all, so the panel stayed empty. The panel now asks tmux for its clients while it is open.

With `allow-passthrough off` the panel names the setting, and the chat and the prompt next to it work.

### Notes with omp

![A note on a button and one on an area](browser-notes.png)

One note on a button and one on an area went to omp with the question what each box surrounds, and to click the button of note 1. omp named both from the screenshot, clicked the button on the shared page with the command from the prompt, and quoted the error message. The panel showed the error message too.

## The wireframe

The browser panel of the wireframe (`wireframe-browser.lua`) on Linux with Neovim 0.12.6, Ghostty 1.4.0 on a headless display, agent-browser 0.45.1, tmux 3.8 and herdr 0.9.5. Keys were sent to Neovim over its socket and the screen was captured from the display.

![Letters for picking an element](wireframe-web-hints.png)

## Results

| Check | Result |
|---|---|
| Real page shown beside the chat | Works |
| `a` then a letter puts a numbered note on an element and a line in the prompt | Works |
| `Ctrl-v` then `a` puts a note on an area | Works |
| `f` types into a field and clicks a button | Works, checked by reading the page |
| `J`, `K`, `r`, `x`, `o`, `H`, `L` | Work, checked by reading the page |
| `y`, then running the copied command in a shell without `XDG_RUNTIME_DIR` | Reads the same page |
| Another process opens a different page | The panel shows the new page and its name, and the note count goes back to zero |
| `Space jb` in the Cockpit layout | The browser takes the place of the Changes panel, and `Space jd` switches back |
| Command palette over the page, switching to another layout | No image left behind |
| Another process clicks the button while Neovim waits for a key | The error message appeared in the panel |
| tmux with `allow-passthrough on` | Works |
| tmux detached, terminal closed, attached again | Works with `focus-events on`. Without it the panel stayed empty |
| Neovim server, terminal closed, attached again with `--remote-ui` | Works, notes kept |
| herdr with `kitty_graphics = true`, terminal closed, attached again | Works, notes kept |
| tmux without passthrough | The panel says the terminal cannot show images, the rest works |
| Quit Neovim | The hidden browser stopped in four runs out of four |

## Found on the way

- Deleting an image too early leaves a black panel while Neovim waits for a key. The new image must be on screen first, and ids must not be reused right away.
- agent-browser looks for its session in `XDG_RUNTIME_DIR`. Some agents run shells without that variable and silently get a second browser. Setting `AGENT_BROWSER_SOCKET_DIR` on both sides fixes it.
- A Neovim server has no terminal, so the cell size has to come from the terminal of the attached client.
- Stop refreshing before closing the browser. A late screenshot starts it again.

## Speed

From a change in the page until its colour was on the screen, five times each, in Ghostty on a headless display with a copy of the author's config. The screen was read every 6 to 9 ms. The last column is the same after a canvas had changed at 60 frames per second for four seconds, measured once.

| Version | Font size | Change to screen | After four seconds of movement |
|---|---|---|---|
| e8314b6, a screenshot every 500 ms | 12 | 108 to 559 ms | 450 ms |
| 149c2f7, live pictures from Chromium | 12 | 61 to 77 ms | 135 ms |
| 149c2f7 | 9 | 61 to 79 ms | 91 ms |
| 149c2f7, page with two pixels for each CSS pixel | 22 | 60 to 66 ms | 65 ms |

A page is now also shown while it loads. Before, the panel waited until everything had arrived, for example a slow image.

### Before the plugin

A PNG screenshot took 40 to 53 ms. The agent-browser stream reached about 60 frames per second but only as JPEG, which the kitty graphics protocol does not accept. The wireframe takes a screenshot every 500 ms. The plugin can use the stream as a signal that the page changed.

## Not tried

kitty and other terminals, SSH, macOS, pages with constant animation, a real agent driving the page, sending the screenshot to an agent. All three agents tested over ACP say they accept images.
