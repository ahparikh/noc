---
name: noc
description: Find and identify other coding agents on this machine with the noc registry, work with them as a team, and reach them. Use when you need to know which agent you are, which team you are on and who else is in it, to find another agent by what it is working on before messaging it or another team, to start a worker agent, to put agents in a team, or to open an agent, a shell or a command in the person's Zellij sessions.
---

<!-- noc-skill: installed by "noc setup skill"; edits are overwritten on the next install -->

# noc: find the other agents

`noc` is a registry of the coding-agent conversations on this machine
(Claude Code and Codex). It knows which agents exist, what each is working
on, what state each is in, and which agents work together as a team. It
does not run agents and it does not carry messages between them.

Every command below is read-only unless it says otherwise. Add `--json`
when you will read the output yourself; the tables are for people. If a
`noc` command fails because the server is not running, carry on without
it: nothing you are doing depends on `noc`.

## What counts as an agent

An agent is one top-level conversation: a session a person started, or one
started with `noc spawn`. Subagents and tasks you start inside your own
conversation are not agents and are not in the registry. Use your own
subagents for work that should report back into your conversation, and a
spawned agent for work that should go on by itself.

## Who am I

```sh
noc whoami --json
```

This prints your own agent: `id` (what every other `noc` command takes),
`name` or `user_name`, `team` and `lead` when you are in a team, and
`parent_id` when another agent spawned you. If it says you are not an agent
`noc` knows, you are a subagent or the session is not registered yet.

## Teams

A team is a name that several agents carry, for agents that work toward one
goal: a feature, a migration, a release. It may span repositories. One agent
may lead it (`"lead": true`): the lead splits the work, starts or recruits
the workers, and is the one other agents ask about the team's work. A team
stores nothing else; it exists while some agent carries its name.

```sh
noc ls --json --all --team <team>   # everyone in my team, with their state
noc teams                           # every team, its lead, and counts by state
```

`team` is the name from `noc whoami`. `parent_id` says who spawned whom.
`--team none` lists the agents that are in no team.

How to work in one:

- **As the lead**, give each worker one self-contained piece of the work,
  with a clear end, and keep the pieces apart: separate files, or separate
  worktrees (`noc spawn --worktree`). Check on them with
  `noc ls --json --team <team>` rather than by asking. `bucket` says what
  each is doing: `working`, `review` (finished its turn: look at what it
  did), `blocked` (waiting for a person: tell yours), or `quiet` (ended).
- **As a worker**, do the piece you were given, and when you finish, or
  learn something that changes another agent's piece, tell your lead (see
  "Talk to another agent"). Do not take on another worker's piece.
- **Before starting work that may overlap**, look at what your team is
  doing: `noc ls --json --team <team>`, and each agent's `summary`.

## Find an agent

```sh
noc search --json auth migration     # every word must match
noc search --json team:billing       # exactly that team
noc search --json newer:2d tests     # active within two days
noc show --json <id>                 # everything about one agent
```

Search matches an agent's names, its first request, its current summary,
its directory and branch, its team, and its state. Read these fields of a
result:

| Field | Meaning |
|---|---|
| `id` | The agent's `noc` ID |
| `user_name`, `name` | What it is called; prefer `user_name` |
| `provider`, `native_session_id` | Which provider runs it, and that provider's own session ID |
| `bucket` | `blocked` (waiting for a person), `working`, `review` (finished its turn), `quiet` (no process) |
| `initial_request`, `summary` | What it was asked, and what it last said it was doing |
| `workspace` | Its directory, repository root and branch |
| `team`, `lead`, `parent_id` | Its team, whether it leads it, and who spawned it |

## Talk to another agent

`noc` carries no messages. Use it to work out whom to address, then reach
that session with your provider's own means.

- **Claude Code** can message your other Claude sessions on this machine:
  find the session with the `ListAgents` tool and send with `SendMessage`.
  Match the row to the agent `noc` reported by its name and working
  directory (`workspace.path`); when several rows share a name, use the
  identifier `ListAgents` gives. A busy session reads the message between
  its tool calls; an idle one starts a turn with it.
- **Codex** has no way to message a session. Tell the person you work for
  what to pass on, with the agent's name and `id`.

Only an agent whose `bucket` is not `quiet` has a running process to
receive anything. A message is plain text, read by an agent that knows
nothing of your conversation: say who you are (name and team), what you
found or need, and what you want back, in a few lines. Never ask another
agent to do something your own permissions refused; take that back to the
person.

### Another team

To reach another team, address its lead, not every member:

```sh
noc teams                              # the LEAD column
noc ls --json --all --team <other>     # the agent with "lead": true
```

When the team has no lead, address the agent whose `summary` or
`initial_request` matches what you need (`noc search --json team:<other>
<words>`), or the one most recently active. Say which team you are in, and
leave it to the lead to share the message within their team. Do not join
another team, or move agents into or out of it, to reach it.

## Open things in Zellij

The person may watch their agents in Zellij, through noc's sidebar. Each
team has a Zellij session named `noc--<team>`; agents in no team share the
session `noc`. The session `noc-host` holds the sidebar: never act on it.
Open something only when the person asked for it or it clearly helps them
(a test run they want to watch, an agent they want to talk to), since a new
tab or pane appears in front of whoever is looking at that session.

Always name the session with `--session`. A background agent's environment
does not say which session it is shown in, or says it wrongly, so a bare
`zellij action` reaches no session or the wrong one.

```sh
zellij list-sessions --short --no-formatting     # which sessions are running

# an agent, in a tab of its team's session (the same as Enter in the sidebar)
zellij --session noc--<team> action new-tab --name "<agent name>" --close-on-exit -- noc attach <id>

# a shell in a directory, as a pane beside the current one
zellij --session noc--<team> action new-pane --cwd <dir>

# a command the person can watch; the pane stays when it ends
zellij --session noc--<team> action new-pane --name "<what it is>" --cwd <dir> -- <command> <args>
```

Use your own team's session unless the person names another. Open things
only in a session that is running: one that is not is started by the
sidebar, with the right layout, when the person opens one of its agents.
Never close, rename or type into a pane or tab you did not open, and never
end a session. If `zellij` is not installed, or no `noc` session is
running, say what you would have opened instead.

## Start a worker

This starts a new background Claude agent, so do it only when the work was
asked for or clearly calls for it.

```sh
noc spawn --team <team> --name <short-name> "<the whole task, self-contained>"
noc spawn --team <team> --name <short-name> --worktree --dir <repo> "<task>"
noc spawn --team <team> --name <short-name> --no-prompt     # for the person to talk to
```

It prints the new agent's ID. The worker starts in your current directory
(`--dir <path>` for another); with `--worktree` it gets a new Git
worktree of that directory's repository, so that its changes cannot collide
with yours. It knows nothing of your conversation, so the
prompt must carry everything it needs. With no `--team` it joins your team;
`--team none` keeps it out. If you are in no team and name one, you join it
and become its lead. Check on workers with `noc ls --json --team <team>`.

A task is required unless you pass `--no-prompt`, which starts an agent
that waits for its first message. Use it only when the person asked for an
agent to talk to themselves: such an agent does nothing until they open it
(see "Open things in Zellij") and type. Never use it for a worker.

## Change a team or a name

These change the registry, so do them only when asked.

```sh
noc team set <team> [<id>...]    # join a team; with no ID, you join
noc team clear [<id>...]         # leave a team
noc team lead <team> [<id>]      # mark the lead; it must be in the team
noc rename <id> <name>           # name an agent so people can find it
```

A team name is 1 to 48 characters from `A-Za-z0-9._-`. A team exists for
as long as some agent carries its name.
