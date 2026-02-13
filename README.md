# Hivemind

MVP CLI for launching repo-scoped Zellij sessions with a generated pane layout.

## Requirements

- `zellij`
- `bash`

## Build And Install

```bash
make check
make install
```

This installs `hivemind` to `~/.local/bin/hivemind` by default.

If `~/.local/bin` is not on your `PATH`, add this to your shell profile:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

## Usage

```bash
hivemind 2      # Start a fresh session for this repo with 2 panes
hivemind attach # Attach to this repo's session
hivemind resume # Attach, or restart with last pane count
hivemind list   # List sessions
hivemind status # Show project session + pane status
hivemind panes  # List pane metadata for this project
hivemind focus 2
hivemind command-bar
hivemind new    # New agent pane (short default)
hivemind new agent "fix auth flow"
hivemind new claude "investigate failing tests"
hivemind new codex "write integration tests"
hivemind new shell
hivemind new shell npm run dev
hivemind new monitor
hivemind kill 3
hivemind pipe 2 new agent "debug this output" -n 80
hivemind pipe 2 1 -n 50
hivemind review 1 3 "which implementation is safer?"
hivemind diff 1
hivemind pr 1 --title "Fix auth race" --draft
hivemind merge 1
hivemind cleanup
hivemind settings default_agent codex
hivemind settings refresh 5
hivemind stop   # Stop this repo's session
hivemind clean  # Remove project-local hivemind state
```

By default, `hivemind N` launches `N` agent panes using:
- `HIVEMIND_DEFAULT_AGENT` if set
- `~/.hivemind/config.toml` (`default_agent = "..."`) if present
- fallback auto-detect: `claude`, then `codex`

Pane count currently supports `1-24`.

For counts greater than `4`, Hivemind creates additional Zellij tabs and groups panes in sets of 4 per tab.

Navigation is configured by Hivemind runtime config:
- `Alt+Tab`: next pane
- `Alt+Shift+Tab`: previous pane
- `Alt+1..9`: focus Hivemind pane number
- `Ctrl+Space`: open floating command bar
- `Alt+f`: toggle focused pane fullscreen
- `Ctrl+q`: detach session

## In-App Command Bar

Inside the floating command bar (`Ctrl+Space`), use shorthand commands:

```bash
new "fix auth flow"                  # default agent pane
claude "investigate flaky test"
codex "write regression tests"
shell npm run dev
monitor
2 > 1 -100                           # pipe last 100 lines from pane 2 into pane 1
2 > codex -80 "debug this"           # pipe into a new codex pane
? 1 3 5 "which implementation is better?"
settings                             # guided prompts for available keys
```

Command bar UX:
- `Tab` completion for commands, pane numbers, and settings keys/values
- inline command help + examples shown when opened
- guided `settings` prompts (`default_agent`, `refresh`) when values are missing

## White Label Startup

By default, Hivemind writes and uses a local runtime Zellij config per session to suppress startup tips/release notes and disable session resurrection metadata.

To keep Zellij's default startup panels:

```bash
HIVEMIND_WHITE_LABEL=0 hivemind 2
```
