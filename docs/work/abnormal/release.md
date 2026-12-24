# Release: abnormal.nvim

## Delivered
FILL: version, commit, URL or file with its SHA-256

## Provenance
All code in the repository was written for it and is under MIT. The table of marks that place images comes from the documentation of the kitty graphics protocol. The plugins it needs are installed by lazy.nvim at pinned commits and are not shipped. Their licences are listed in `plan.md`.

## Lessons
- Test the terminal interface with real key presses in a pseudo-terminal. The headless specs missed the wrong order of typed letters in the prompt.
- After closing or opening a terminal, wait until it has left or attached. A fixed pause made one case talk to the server of the case before it.
- Copy a config with `cp -aL` before a trial. A copied symlink still writes to the real config.
- Give a reviewer few checks at a time. Long lists came back with checks left out.
