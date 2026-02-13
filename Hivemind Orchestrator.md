# Hivemind

We are building this to make vibe-engineering across multiple agents more powerful.

Goals:

* Speed of usage for claude code, make it easy to manage multiple agents at once
* Visibility into changes being made in the different worktrees (we should have this as a special pane that is constantly summarising the changes across worktrees, and also handles merging and pushing PRs)
* Reduced friction when it comes to merging / handling worktrees into a PR
* Easy integration with shells running components of our full-stack applications during development (being able to pipe the content in these panes into a chosen or new pane would be fantastic)
* Improved developer experience through shortcuts and customisations focused on our claude code / codex usage for navigation and organisation

**Speed and ease** — this is the core. `swarm` starts a session, you spin up agents fast, navigate between them instantly. `Alt+arrows` to move between panes, `Alt+w` for the modal to create new ones, `Alt+q` to close. Muscle memory stuff.

What emerges from this is that we are not building a fully-autonomous agent orchestration tool, but rather a powerhouse where we aren't just creating a native tmux experience for coding agents, but actually embedding the relationships of them within.

1. We open a pane that monitors all of the current git diffs across other panes and summarises the changes (if there are new ones) every N minutes to give context to the user. 
2. We open a blank shell pane and run docker compose on it. After a while there is an issue in the logs - we start a new codex pane that includes a prompt to fix the issue and is piped the last N lines from the docker compose pane (appended into the prompt)
3. We open a new agent pane which is given two worktrees and asked to review the code and judge which is the better implementation and why.

On top of that we have shortcuts for navigating between panes, can click/use cursor, have more user friendly typing than terminals usually offer etc.

Workflow:

```
cd ~/projects/my-new-project
swarm start 3          # launch 3 agents on this repo
swarm                   # launch with defaults (e.g. 2 agents)
swarm status            # show running sessions
swarm attach            # reattach to this project's session
swarm stop              # clean up worktrees and kill session
```

I want it so that we have a quick way to:

- Create a new pane with claude code (as a scratchpad)
- Create a new pane with claude code (with a new worktree)
- Return cursor to the "command" pane
- Create a new pane with blank shell



---



# Swarm — Technical Specification

## Vision

Swarm is a developer tool that treats terminal panes not as isolated shells, but as connected nodes with relationships. It wraps Zellij to provide a native multiplexer experience purpose-built for working with multiple coding agents (Claude Code / Codex) alongside application processes, with first-class support for piping context between panes, git worktree management, and live visibility into what each agent is doing.

You are the orchestrator. Swarm removes the friction.

------

## Core Concepts

### Pane Types

Every pane in Swarm has a **type** that determines its behaviour and what it can do:

| Type      | Description                                                  | Example                               |
| --------- | ------------------------------------------------------------ | ------------------------------------- |
| `agent`   | A coding agent (Claude Code / Codex) running in a git worktree | `swarm new agent "fix auth bug"`      |
| `shell`   | A plain shell, optionally running a command                  | `swarm new shell "docker compose up"` |
| `monitor` | A read-only pane that watches other panes and summarises activity | Auto-created on session start         |

Pane types matter because they define **what can connect to what**. A shell's output can be piped into an agent. An agent's worktree can be watched by the monitor. Two agent worktrees can be fed into a third agent for review.

### Pane Relationships

This is the key differentiator. Panes can have directed relationships:

- **pipe**: Capture the last N lines from a source pane and inject them into a target pane's context. Example: docker compose logs → new agent with a prompt to fix the error.
- **watch**: The monitor pane watches all agent panes, polling their worktree diffs and summarising changes on an interval.
- **review**: A special agent pane that receives two or more worktree diffs as context and is prompted to compare/review them.

These relationships are explicit and user-initiated (via the command pane or shortcuts), not automatic.

------

## Architecture

### Technology Stack

| Component             | Technology             | Rationale                                                    |
| --------------------- | ---------------------- | ------------------------------------------------------------ |
| CLI entry point       | Bash                   | Simple, no build step, handles argument parsing and session lifecycle |
| Multiplexer           | Zellij                 | Pane management, layouts, mouse support, keybindings, floating panes |
| Layout generation     | KDL (generated by CLI) | Zellij's native layout format, generated dynamically per session |
| Command pane REPL     | Python                 | Richer string handling, colour output, easier to maintain than bash for interactive use |
| Monitor pane          | Python                 | Polls git worktrees, formats diff summaries, manages refresh intervals |
| Interactive selectors | gum (Charm)            | Pretty menus and text inputs for the command pane's interactive flows |
| Prompt                | Starship (optional)    | Shows branch/worktree info per-pane without needing the monitor |
| Git isolation         | Git worktrees (native) | Each agent pane gets its own worktree branching off the main branch |

### Directory Structure

```
~/.swarm/                     # Global config
  config.kdl                  # Zellij keybindings and theme
  swarm.toml                  # Swarm defaults (agent count, refresh interval, etc.)

<project-root>/
  .swarm/                     # Per-project session state
    session.json              # Active session metadata (pane IDs, types, relationships)
    trees/                    # Git worktrees
      agent-1/
      agent-2/
      ...
```

### Process Model

```
swarm start 3
  │
  ├── Creates .swarm/ directory and git worktrees
  ├── Generates KDL layout file
  ├── Launches Zellij session with layout
  │     │
  │     ├── Pane 0: Monitor (Python script)
  │     │     └── Polls all agent worktrees every N minutes
  │     │     └── Runs git diff --stat, git log, summarises changes
  │     │     └── Writes summary to terminal with colour formatting
  │     │
  │     ├── Pane 1: Command REPL (Python script)
  │     │     └── Accepts user commands
  │     │     └── Controls Zellij via `zellij action` CLI
  │     │     └── Manages git worktrees
  │     │     └── Orchestrates pane relationships (pipe, review)
  │     │
  │     ├── Pane 2-4: Agent panes (Claude Code in worktrees)
  │     │     └── Each in .swarm/trees/agent-N/
  │     │     └── Each on branch swarm/agent-N
  │     │
  │     └── (Additional panes created on demand)
  │
  └── Writes session.json with pane metadata
```

------

## Features

### 1. Session Management

```bash
swarm                      # Start with defaults (2 agents) in current git repo
swarm start [N]            # Start with N agent panes
swarm attach               # Reattach to this project's session
swarm resume               # Reattach, or restart with existing worktrees if session died
swarm list                 # List all active swarm sessions across projects
swarm stop                 # Kill session, optionally clean up worktrees
```

The CLI detects the git repo root from the current directory (like Claude Code does). Session names derive from the repo directory name.

### 2. Command Pane

A persistent REPL pane where the user types commands. This replaces the need to memorise dozens of shortcuts. The command pane is always present and can be focused with a single shortcut (`Alt+;` or similar).

**Pane lifecycle:**

```
> new agent                           # New agent pane in a fresh worktree
> new agent "fix the auth bug"        # New agent with an initial prompt
> new shell                           # New blank shell pane
> new shell "docker compose up"       # New shell running a command
> kill 3                              # Kill pane 3 and clean up its worktree
> list                                # Show all panes with their types and statuses
```

**Piping between panes:**

```
> pipe 3 → new agent "debug this"     # Capture pane 3's last 100 lines, create new agent with that context
> pipe 3 → 2                          # Pipe pane 3's recent output into pane 2's agent as context
> pipe 3 → new agent -n 50            # Pipe last 50 lines specifically
```

Implementation: Uses Zellij's scrollback dump (`zellij action dump-screen`) to capture pane output, then injects it into the agent's prompt or writes it to a context file the agent is instructed to read.

**Review:**

```
> review 2 4                          # New agent that reviews worktrees from panes 2 and 4
> review 2 4 "which handles errors better?"  # Review with a specific question
```

Implementation: Runs `git diff main...branch` for each specified agent's worktree, concatenates the diffs with labels, and creates a new agent pane with this as its initial context/prompt.

**Git operations:**

```
> diff 2                              # Show full diff for pane 2's worktree (opens floating pane)
> pr 2                                # Create a PR from pane 2's worktree branch
> pr 2 --title "Fix auth" --draft     # Create a draft PR with a title
> merge 2                             # Merge pane 2's branch into main, clean up worktree
> cleanup                             # Remove all finished worktrees
```

**Session:**

```
> status                              # Detailed status of all panes and worktrees
> help                                # Show available commands
> config refresh 5                    # Set monitor refresh to 5 minutes
```

### 3. Monitor Pane

A small pane (pinned to the top or bottom) that provides at-a-glance visibility into all agent activity. Refreshes every N minutes (configurable, default 2).

**Display format:**

```
╭─ Swarm Monitor ─ my-project ─ 3 agents ─ refreshed 14:32 ──────────╮
│                                                                      │
│  [2] agent-1 (swarm/agent-1) ● active                               │
│      +42 -18 across 3 files │ last: "refactor auth middleware"       │
│                                                                      │
│  [3] agent-2 (swarm/agent-2) ● active                               │
│      +156 -23 across 7 files │ last: "add user settings endpoints"   │
│                                                                      │
│  [4] agent-3 (swarm/agent-3) ○ idle                                  │
│      no changes                                                      │
│                                                                      │
│  [5] shell (docker compose) ● running                                │
│                                                                      │
╰──────────────────────────────────────────────────────────────────────╯
```

Data sources per agent:

- Branch name: `git -C <worktree> branch --show-current`
- Diff stats: `git -C <worktree> diff --stat`
- Insertions/deletions: `git -C <worktree> diff --shortstat`
- Last commit message: `git -C <worktree> log -1 --oneline`
- Active/idle: check if the Claude Code process in that pane is actively running

### 4. Zellij Configuration

**Keybindings** — minimal but essential. Everything else goes through the command pane:

| Shortcut    | Action                                | Notes                           |
| ----------- | ------------------------------------- | ------------------------------- |
| `Alt+;`     | Focus command pane                    | Primary interaction point       |
| `Alt+↑↓←→`  | Navigate between panes                | Standard movement               |
| `Alt+1-9`   | Jump to pane by number                | Quick access                    |
| `Alt+Enter` | Toggle floating pane (for diffs etc.) |                                 |
| `Alt+f`     | Toggle fullscreen on focused pane     | Useful for reading agent output |
| `Ctrl+q`    | Detach from session                   | Session keeps running           |

**Theme** — clear visual distinction:

- Active pane: bright border (e.g., cyan or green)
- Inactive panes: dim grey border
- Monitor pane: distinct colour (e.g., yellow border)
- Command pane: distinct colour (e.g., magenta border)

**Mouse:**

- Click to focus pane
- Scroll wheel for scrollback
- `mouse_mode true` in config

### 5. Git Worktree Management

Each agent pane gets an isolated worktree:

```
.swarm/trees/agent-1/    →  branch: swarm/agent-1
.swarm/trees/agent-2/    →  branch: swarm/agent-2
```

**Creation:** `git worktree add .swarm/trees/agent-N -b swarm/agent-N` **Cleanup:** `git worktree remove .swarm/trees/agent-N` + `git branch -D swarm/agent-N` **PR creation:** Uses `gh pr create` (GitHub CLI) from the worktree directory **Merge:** `git checkout main && git merge swarm/agent-N` then cleanup

Worktrees persist across session restarts. `swarm resume` detects existing worktrees and reconnects to them rather than recreating.

------

## Layout

Default layout for `swarm start 3`:

```
┌──────────────────────────────────────────────┐
│              Monitor Pane [0]                 │
│   (git diff summaries, agent status)         │
├──────────┬──────────┬────────────────────────┤
│          │          │                        │
│ Agent 1  │ Agent 2  │  Agent 3               │
│  [2]     │  [3]     │   [4]                  │
│          │          │                        │
│          │          │                        │
├──────────┴──────────┴────────────────────────┤
│              Command Pane [1]                 │
│  >                                           │
└──────────────────────────────────────────────┘
```

- Monitor: ~15% height, top, full width
- Agents: ~70% height, middle, evenly split horizontally
- Command: ~15% height, bottom, full width
- New shell panes open as floating or get appended to the agent row
- `diff` and `review` results open in floating panes

For >4 agents, switch to a 2-row grid layout.

------

## Implementation Plan

### Phase 1: Core (target: 2-3 hours with parallel agents)

Deliver a working `swarm` CLI with:

1. **`swarm` bash CLI** — start/stop/attach/resume/list subcommands
2. **KDL layout generator** — dynamic layout based on agent count
3. **Zellij config** — keybindings, theme, mouse support
4. **Git worktree lifecycle** — create/cleanup/merge
5. **Command pane REPL** — Python script handling: new, kill, list, pipe, diff, status, help
6. **Monitor pane** — Python script polling worktrees and displaying summaries

### Phase 2: Polish (target: 1-2 hours)

1. **Pipe implementation** — scrollback capture + context injection
2. **Review command** — diff aggregation + review agent creation
3. **PR creation** — `gh` CLI integration
4. **Resume logic** — detect existing worktrees on restart
5. **gum integration** — pretty selectors for interactive commands in the REPL

### Phase 3: Nice-to-haves

1. **Starship config** — preset config showing worktree/branch info
2. **Tab completion** — bash/zsh completions for swarm subcommands
3. **Configurable refresh interval** — via swarm.toml
4. **Agent prompt templates** — preset prompts for common tasks (debug, review, test)

------

## Dependencies

| Dependency      | Required    | Install                                        |
| --------------- | ----------- | ---------------------------------------------- |
| Zellij          | Yes         | `brew install zellij` / `cargo install zellij` |
| Git             | Yes         | Already installed                              |
| Claude Code     | Yes         | Already installed                              |
| Python 3        | Yes         | Already installed (monitor + command pane)     |
| gum             | Recommended | `brew install gum`                             |
| gh (GitHub CLI) | Optional    | `brew install gh` (for PR creation)            |
| Starship        | Optional    | `brew install starship`                        |

------

## Open Questions

1. **Codex support**: Claude Code uses `claude`, Codex uses `codex`. Should we support both via config, or detect what's available?
2. **Context injection method**: When piping to an agent, do we (a) write a file and tell the agent to read it, (b) paste into the agent's stdin, or (c) use the agent's CLI flags if available? Needs testing.
3. **Monitor diff depth**: Should the monitor show file names, or just stats? File names are more useful but take more space.
4. **Max agents**: At what point does the layout break down? Probably 6-8 before panes get too small. Should we warn or switch to tabs?



---



On first setup we should allow the user to multiselect the coding agents they want to be able to use, and also select a default model to use for each of them selected. We then select the default coding agent when none is specified 



For settings I want it so that once we write settings we are then getting 