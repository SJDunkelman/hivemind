# Hivemind — Technical Specification

## Overview

Hivemind is a developer tool that treats terminal panes as connected nodes with relationships. It wraps Zellij to provide a native multiplexer experience purpose-built for working with multiple coding agents (Claude Code / Codex) alongside application processes, with first-class support for piping context between panes, git worktree management, and live visibility into what each agent is doing.

You are the orchestrator. Hivemind removes the friction.

---

## CLI

Command: `hivemind`

### Session Lifecycle

```bash
hivemind                   # Start with defaults (2 agents) in current git repo
hivemind 3                 # Start with 3 agent panes
hivemind attach            # Reattach to this project's session
hivemind resume            # Reattach, or restart with existing worktrees if session died
hivemind list              # List all active hivemind sessions across projects
hivemind stop              # Kill session, keep worktrees (for resume)
hivemind clean             # Remove all worktrees for this project
```

The CLI detects the git repo root from the current directory. Session names derive from the repo directory name.

---

## Pane Types

Every pane in Hivemind has a **type** that determines its behaviour:

| Type      | Description                                                      | Created via                        |
| --------- | ---------------------------------------------------------------- | ---------------------------------- |
| `agent`   | A coding agent (Claude Code / Codex) running in a git worktree   | `new agent "prompt"` or on startup |
| `shell`   | A plain shell, optionally running a command                      | `new shell "docker compose up"`    |
| `monitor` | A pane that watches other panes and summarises agent activity    | `new monitor`                      |

All pane types are equal grid citizens — they share the same layout space.

---

## Layout

### Grid Model

The base layout unit is a **2x2 grid**. Panes fill the grid as follows:

| Count | Layout                           |
| ----- | -------------------------------- |
| 1     | Fullscreen                       |
| 2     | Side-by-side (2 columns)        |
| 3     | 1 top (full width) + 2 bottom   |
| 4     | 2x2 grid                        |

### Tabs for >4 Panes

When panes exceed 4, Hivemind uses **Zellij tabs** to group panes in sets of 4. Tab 1 holds panes 1-4, Tab 2 holds panes 5-8, etc. Zellij's native tab switching provides navigation between groups.

### Pane Identification

Each pane title shows its number and identity:
```
[1] agent-1 (hivemind/agent-1)
[2] agent-2 (hivemind/agent-2)
[3] shell (docker compose)
[4] monitor
```

---

## Navigation

| Shortcut      | Action                                         |
| ------------- | ---------------------------------------------- |
| `Alt+Tab`     | Cycle panes clockwise                          |
| `Alt+Tab` x2  | Jump to command bar (floating pane)            |
| `Alt+1-9`     | Jump directly to pane by number                |
| `Alt+f`       | Toggle fullscreen on focused pane              |
| `Ctrl+q`      | Detach from session (session keeps running)    |

After using the command bar, the next `Alt+Tab` returns to the previously focused pane.

### Mouse

- Click to focus pane
- Scroll wheel for scrollback
- `mouse_mode true` in Zellij config

---

## Command Bar

The command bar is **hidden by default** — it does not occupy layout space.

### Activation

Double-tap `Alt+Tab` opens the command bar as a **Zellij floating pane**. The user types a command, hits Enter, and the floating pane closes.

### Output

- Command output (e.g. from `list`, `status`) appears in a **floating pane**.
- Errors appear as a **brief notification banner** (non-blocking, auto-dismisses).

### Commands

#### Pane Lifecycle

```
new agent                           # New agent pane (default agent) in a fresh worktree
new agent "fix the auth bug"        # New agent with an initial prompt
new codex "fix the auth bug"        # New Codex agent with a prompt
new shell                           # New blank shell pane
new shell "docker compose up"       # New shell running a command
new monitor                         # New monitor pane (optional, not auto-created)
kill 3                              # Kill pane 3 and clean up its worktree
list                                # Show all panes with types and statuses
```

New panes are **appended to the grid**. If the current tab's 2x2 grid is full, a new Zellij tab is created.

#### Piping Between Panes

```
pipe 3 > new agent "debug this"     # Capture pane 3's last 100 lines, create new agent with context
pipe 3 > 2                          # Pipe pane 3's recent output into pane 2's agent as context
pipe 3 > new agent -n 50            # Pipe last 50 lines specifically
```

Implementation: Uses Zellij's scrollback dump (`zellij action dump-screen`) to capture pane output, then passes it as part of the agent's prompt via CLI flag.

#### Review

```
review 2 4                          # New agent that reviews worktrees from panes 2 and 4
review 2 4 "which handles errors better?"  # Review with a specific question
```

Implementation: Runs `git diff main...branch` for each agent's worktree, concatenates diffs with labels, creates a new agent pane with this as context.

#### Git Operations

```
diff 2                              # Show full diff for pane 2's worktree (floating pane)
pr 2                                # Create a PR from pane 2's worktree branch
pr 2 --title "Fix auth" --draft     # Create a draft PR with a title
merge 2                             # Merge pane 2's branch into main, clean up worktree
cleanup                             # Remove all finished worktrees
```

#### Session

```
status                              # Detailed status of all panes and worktrees
settings default_agent codex        # Change default agent to codex
settings refresh 5                  # Set monitor refresh interval to 5 minutes
help                                # Show available commands
```

---

## Agent Configuration

### Default Agent

The default agent binary is configurable. Set via:
- Config file: `~/.hivemind/config.toml` → `default_agent = "claude"`
- Runtime: `settings default_agent codex`

If not specified, defaults to `claude`.

### Prompt Delivery

Agent prompts are passed via CLI flag:
```bash
claude "fix the auth bug"
codex "fix the auth bug"
```

The agent starts working immediately upon pane creation.

### Agent Types

| Command       | Binary launched |
| ------------- | --------------- |
| `new agent`   | Uses default    |
| `new claude`  | `claude`        |
| `new codex`   | `codex`         |

---

## Git Worktree Management

Each agent pane gets an isolated worktree:

```
.hivemind/trees/agent-1/    →  branch: hivemind/agent-1
.hivemind/trees/agent-2/    →  branch: hivemind/agent-2
```

### Lifecycle

- **Create**: `git worktree add .hivemind/trees/agent-N -b hivemind/agent-N`
- **Cleanup**: `git worktree remove .hivemind/trees/agent-N` + `git branch -D hivemind/agent-N`
- **PR**: Uses `gh pr create` from the worktree directory
- **Merge**: `git checkout main && git merge hivemind/agent-N` then cleanup

### Persistence

- `hivemind stop` **keeps worktrees** by default
- `hivemind resume` detects existing worktrees and reconnects
- `hivemind clean` explicitly removes all worktrees

---

## Monitor Pane

The monitor pane is **optional** — created via `new monitor`. It occupies a grid slot like any other pane.

### Refresh

- **Auto-refreshes** every 2 minutes (configurable via `settings refresh N`)
- **Manual refresh** available via `status` command or shortcut

### Display

```
╭─ Hivemind Monitor ─ my-project ─ 3 agents ─ refreshed 14:32 ─────╮
│                                                                     │
│  [1] agent-1 (hivemind/agent-1) ● active                          │
│      +42 -18 across 3 files │ last: "refactor auth middleware"     │
│                                                                     │
│  [2] agent-2 (hivemind/agent-2) ● active                          │
│      +156 -23 across 7 files │ last: "add user settings endpoints" │
│                                                                     │
│  [3] agent-3 (hivemind/agent-3) ○ idle                             │
│      no changes                                                     │
│                                                                     │
│  [4] shell (docker compose) ● running                               │
│                                                                     │
╰─────────────────────────────────────────────────────────────────────╯
```

### Data Sources

| Data              | Command                                           |
| ----------------- | ------------------------------------------------- |
| Branch name       | `git -C <worktree> branch --show-current`         |
| Diff stats        | `git -C <worktree> diff --stat`                   |
| Insertions/dels   | `git -C <worktree> diff --shortstat`              |
| Last commit       | `git -C <worktree> log -1 --oneline`              |
| Active/idle       | Check if agent process in pane is running         |

---

## Architecture

### Technology Stack

| Component         | Technology             | Rationale                                          |
| ----------------- | ---------------------- | -------------------------------------------------- |
| CLI entry point   | Bash                   | Simple, no build step, argument parsing            |
| Multiplexer       | Zellij                 | Pane/tab management, layouts, floating panes       |
| Layout generation | KDL (generated by CLI) | Zellij's native layout format                      |
| Command bar       | Python                 | String handling, colour output, command parsing    |
| Monitor pane      | Python                 | Polls git worktrees, formats summaries             |
| Git isolation     | Git worktrees          | Each agent gets its own worktree + branch          |

### Directory Structure

```
~/.hivemind/                  # Global config
  config.toml                 # Defaults (agent, refresh interval, etc.)

<project-root>/
  .hivemind/                  # Per-project session state
    session.json              # Active session metadata (pane IDs, types, relationships)
    trees/                    # Git worktrees
      agent-1/
      agent-2/
      ...
```

---

## Dependencies

| Dependency  | Required    | Install                                        |
| ----------- | ----------- | ---------------------------------------------- |
| Zellij      | Yes         | `brew install zellij` / `cargo install zellij` |
| Git         | Yes         | Already installed                              |
| Claude Code | Yes         | Already installed                              |
| Python 3    | Yes         | Already installed                              |
| gh (GitHub) | Optional    | `brew install gh` (for PR creation)            |

---

## Implementation Priority

1. **Full UX skeleton** — Layout with all pane types, Zellij config, keybindings
2. **Basic commands** — `new agent`, `new shell`, `kill`, `list` working in command bar
3. **Git worktree integration** — Create/cleanup/merge worktrees
4. **Monitor pane** — Polling, diff summaries, refresh
5. **Pipe / review** — Scrollback capture, context injection, diff comparison
6. **PR creation** — `gh` CLI integration
7. **Resume logic** — Detect existing worktrees on restart
