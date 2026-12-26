# The Zellij frontend

`zellij-noc` shows the noc registry as a sidebar beside your own Zellij
session. From it you open, focus, rename and stop agents. It is one WASM
plugin, loaded from a release URL, and two layout files and a theme that
live in your dotfiles.

Exact behavior is specified in [spec/07-zellij-panel.md](spec/07-zellij-panel.md)
(what the sidebar shows and its keys) and
[spec/08-zellij-host.md](spec/08-zellij-host.md) (how it works with Zellij).

## How it is arranged

```
┌ host session: noc-host ────────────────────────────────────────────┐
│ ┌───────────────┐ ┌ guest pane ──────────────────────────────────┐ │
│ │ Blocked  1    │ │ inner session: noc                           │ │
│ │ Working  2    │ │   your tabs, panes, keys and theme,          │ │
│ │ Review   2    │ │   exactly as you configured them             │ │
│ │ [?] keys    ● │ │                                              │ │
│ └───────────────┘ └──────────────────────────────────────────────┘ │
└────────────────────────────────────────────────────────────────────┘
```

- The **host session** has one tab with two panes: the sidebar, and a guest
  pane that keeps a client of the inner session attached.
- The **inner session** is your ordinary Zellij session. Agents open in it
  as tabs and panes. Each team has an inner session of its own beside it,
  `noc--<team>`, and the guest pane shows one of them at a time (see
  [Keys](#keys)).
- The host sees every key first, but binds only a few (below). Every other
  key goes to the inner session unchanged.

Requires Zellij 0.46, and `noc` installed and set up (see the
[README](../README.md)).

## Set up

Everything the sidebar needs is in two layout files and a theme file, all from [`zellij/config/`](../zellij/config/). You put them into
your Zellij configuration once per machine and keep them with the rest of
it. Nothing is generated, and your `config.kdl` is not touched.

One script copies them, straight from GitHub:

```sh
curl -fsSL https://raw.githubusercontent.com/ahparikh/noc/main/zellij/install-config.sh | bash
curl -fsSL https://raw.githubusercontent.com/ahparikh/noc/main/zellij/install-config.sh | bash -s -- --check   # only say what would change
```

From a checkout, `make zellij-install-config` runs the same script
(see [Installing the files](#installing-the-files)). By hand, it is:

1. **Host layout**: copy
   [`zellij/config/layouts/noc-host.kdl`](../zellij/config/layouts/noc-host.kdl)
   to `~/.config/zellij/layouts/noc-host.kdl`. It holds the sidebar plugin
   and every one of its settings.
2. **Inner layout**: copy
   [`zellij/config/layouts/noc-inner.kdl`](../zellij/config/layouts/noc-inner.kdl)
   to `~/.config/zellij/layouts/noc-inner.kdl`. It holds what your session
   has only inside the pair (see
   [Settings for the inner session only](#settings-for-the-inner-session-only)).
3. **Theme**: copy
   [`zellij/config/themes/noc-blue.kdl`](../zellij/config/themes/noc-blue.kdl)
   to `~/.config/zellij/themes/`.

## Start and stop

From a plain terminal (not inside Zellij):

```sh
zellij attach --create noc-host options --default-layout noc-host
```

That one line starts the pair, or attaches to it when it is already
running, so it is worth an alias:

```sh
alias znoc='zellij attach --create noc-host options --default-layout noc-host'
```

`Alt d` detaches and leaves both sessions running. To end the pair, with
every team's session and every tab in them, run `zellij kill-session noc-host`.
Claude background sessions run on without their tabs.

The host session also ends by itself when the last inner session does.
`noc` and the teams' sessions (see [below](#keys)) are equal in this:
quitting `noc` while a team's session runs shows that one instead.

The first time, the sidebar shows Zellij's permission prompt for the plugin.
Answer `y`. Zellij remembers the answer for that plugin location.

If Zellij shows its own welcome screen in new sessions, it shows it in both
sessions of the pair. `Ctrl c` in that screen turns it off for good.

### In a browser

The host session allows Zellij's web client (`web_sharing "on"` in
`layouts/noc-host.kdl`). Nothing is served until you start Zellij's web
server yourself:

```sh
zellij web --create-token   # shown once; the browser asks for it
zellij web -d               # serves on 127.0.0.1:8082
```

Then open `http://127.0.0.1:8082/noc-host`. Open the host, not the inner
session: the inner session shows inside it, beside the sidebar. A browser
may keep some keys for itself. To keep the host out of the browser, set
`web_sharing "off"` in the layout and start the pair again.

## Keys

In the host session, anywhere:

| Key | Action |
|---|---|
| `Alt m` | Move the keyboard to the sidebar, or back to the inner session |
| `Alt o` | Hide the sidebar (the inner session fills the window), or show it |
| `Alt [` / `Alt ]` | Show the previous / next running session of the pair (the teams' sessions and the inner session, in the Teams section's order) and give it the keyboard |
| `Alt d` | Detach. Both sessions keep running; the start line attaches again |

These are bound in `layouts/noc-host.kdl`; change them there. The
sidebar's help view (`?`) lists the defaults.

Every other key goes to whichever side has the keyboard: to the sidebar,
whose keys are below, or to the inner session on show. The inner session
starts locked (`inner_mode`), and what it does with a key depends on its
mode:

| Inner session's mode | Where a key goes |
|---|---|
| Locked | To the program in the pane, an agent as a rule. Zellij takes only `Ctrl g`, which unlocks, and what you bind in `locked` or `shared` |
| Normal (unlocked) | Zellij takes the keys it binds (`Ctrl p`, `Ctrl t`, `Ctrl o` and so on); every other key goes to the program in the pane. `Ctrl g` locks |
| Pane, Tab and the other modes | Only that mode's keys do anything, until it returns to Normal |

These are your own Zellij keys, from `config.kdl`; the ones named are
Zellij's defaults.

In the sidebar (after `Alt m`):

| Key | Action |
|---|---|
| `j` / `k`, `gg` / `G`, `Ctrl d` / `Ctrl u` | Move |
| `Enter` / `l` | Open the agent in its team's session (focus it if it is already open), or open a Quiet section; on a team heading, fold or open the team |
| `o` | Show the session of the selected team, or of the selected agent's team, without opening anything |
| `Tab` | Give the keys to the other list: Agents or Teams |
| `Shift Tab` | Give the keys to the Details section, to scroll it, and back to the list |
| `S` | Close the Teams section to its title, or open it again |
| `h` | Close a Quiet section; when grouped by team, fold the team |
| `v` | Group the list by team, or by status again |
| `p` / `s` | Open the agent as a pane / a stacked pane in the current inner tab |

A pane the sidebar opens for an agent (with `Enter`, `p`, `s` or a respawn)
closes when its client exits, for instance when you quit Claude with
`Ctrl c`: there is no "exited" pane left to close by hand. If `noc attach`
fails instead, its message goes with the pane; open the agent again with
`p` to see it, or run `noc attach <id>` in a shell.
| `w` | Open a shell in the agent's worktree |
| `D` / `d` | Close the Details section to its title, or open it again / open the details window (closing it returns you to the sidebar) |
| `n` | Rename the agent |
| `t` | Put the agent in a team: type a name (`Tab` completes to an existing team), `Enter` joins it, making the team if it is new |
| `T` | Take the agent out of its team |
| `a` | Start a new Claude agent in the team selected in **Agents** (its heading or any of its agents) or in **Teams** (below) |

When `t` or `T` moves an agent to another team, a pane the sidebar opened
for it in its old team's session is closed, and the agent is listed under
its new team; `Enter` opens it there. Closing is safe for a Claude
background session, whose pane is only a window onto it; any other agent's
live pane stays where it is, since closing it would end the agent.
| `x` | Stop the agent (asks `y`/`n`) |
| `r` | Respawn the agent (asks `y`/`n`): restart a Claude background session so it runs the Claude version installed now, with its conversation kept. Its pane in the session on show is replaced by a new one attached to it, which gets the keyboard; when it has none there, it is opened as `Enter` would |
| `R` | Refresh |
| `/` | Search (below) |
| `u` | Check now for a newer plugin release |
| `i` | Open or close the status box (also: click the status line) |
| `?` | Help |

After `Enter`, `p`, `s` or `w` the keyboard returns to the inner session.
The sidebar's selection follows the pane you are working in.

`/` searches. Type words to match an agent's name, folder, branch or
request; add `older:14d` for agents idle that long or more, or `newer:3d`
for ones active within it (`d` days, `w` weeks, `h` hours). The list
narrows as you type and includes agents too old for the normal view, so
`/older:3w` finds the conversations you left weeks ago. `Enter` keeps the
results and gives the keys back to the list, `/` edits the search, `Esc`
ends it. The same search is `noc search` in a shell.

`v` groups the list by team (`noc team`, `noc spawn --team`): one group per
team, by name, then the agents in no team under `no team`. In a group the
team's lead comes first, then the other agents in the
usual order, with the Quiet ones behind one `Quiet` row. `Enter` on a
heading folds the team; a folded heading says what in it needs you
(`billing  4  1 blocked · 2 working`). An agent is one row of the list; its
folder, team and provider are in the details (`D`), and its request and
latest message in the details window (`d`). A search shows
a flat list in either grouping.

`a` asks where the new agent should work: the repositories this team's
agents are in, the last used first, then those of your other agents, then
`other path…`, where you type one. `Enter` starts it as a background session
in the team and opens it in the team's session, waiting for your first
prompt. It gets a new worktree of the repository, so it never shares files
with another agent; press `m` first to start in the main checkout instead. A
folder in no repository is used as it is. The list comes from where agents
have worked, ended ones too: a team stores nothing of its own. Claude
refuses a folder you have not trusted yet: run `claude` there once. When a
start fails, `i` says why. This needs a `noc` from the same release or later.

Each team has an inner session of its own, named `noc--<team>`; the
agents in no team share the inner session `noc`. The guest pane shows one
session at a time. `Enter` on an agent shows its team's session and opens the
agent there as a tab (or focuses it where it is already open), and the tab
bar starts with the team whose session you are looking at, or `no-team`. A session is created the first time it is needed, from
`layouts/noc-inner.kdl`, and keeps running, with all of its tabs, while
another session is on show. Moving between sessions does not detach anything.
`p`, `s` and `w` act in the session on show. When a team's session ends (you
closed its last tab, or ran `zellij kill-session noc--<team>`) the guest
pane shows `noc` again, or, when `noc` has ended too, a team's session that
is still running. Opening an agent in no team starts `noc` again. When no
inner session is left the host session ends.

The sidebar has three sections, each under its title: **Agents**, the
list, with each agent's age at the right edge of its row; **Teams**,
every inner session that is running; and **Details**, about the row
selected in whichever list you were last in. In Teams `→` marks the
session you are looking at, and each row says what its team's agents need
(`auth  1 blocked · 2 working`, or `quiet`).

`S` and `D` close Teams and Details to their title row and open them
again; with both closed the list has the whole sidebar but two rows. `Tab`
moves the keys between Agents and Teams, and `Shift Tab` into the
details of the list you are in and back out; the section that has them has
its title in the accent colour.

- In **Teams**, `j`/`k` move, `Enter` shows the session and returns the
  keyboard to it, and `x` ends it after asking (the last one
  cannot be ended from here: that would end the pair). `Esc` or `h` goes back to the agents.
- In **Details**, `j`/`k` (and `Ctrl d`/`Ctrl u`, `gg`/`G`) scroll when
  there is more than fits, and the title says which lines you are looking
  at (`Details  3-13/15`). `l`/`h` or the arrow keys move it sideways, to
  read a line longer than the sidebar. Any other key acts on the agent or
  session the details are about, and `Esc` goes back to its list.

Grouped by team, a team whose agents are all Quiet is not listed among the
others: such teams are behind one `Quiet teams  N` row at the end, which
`Enter` opens. A team comes back, with all of its agents, when one of them
is at work again, which includes a new agent given that team's name.

A tab that holds one agent is named after it and renamed when the agent's
name changes. That applies to tabs the sidebar opened and to tabs still
called `Tab #N`; a tab you named yourself keeps your name. An agent you
attach by hand in a shell (`claude attach <id>`) counts like one the
sidebar opened.

## Configuration reference

Everything is in the `plugin` block of `layouts/noc-host.kdl`:

```kdl
plugin location="https://github.com/ahparikh/noc/releases/download/v0.6.1/zellij-noc.wasm" {
    noc_bin "noc"
    guest_session "noc"
    icons "unicode"
    poll_interval_ms "1000"
    home_theme "my-theme"
    away_theme "my-theme-away"
}
```

The settings are read when the host session starts: after a change, end the
pair and start it again.

| Setting | Default | Meaning |
|---|---|---|
| `noc_bin` | `noc` | The noc executable. A bare name is looked up on the `PATH` Zellij was started with. Use an absolute path if the sidebar reports that it cannot run noc. |
| `guest_session` | `noc` | The inner session's name. Must match `inner=` in the layout. A team's session is this name, `--`, and the team's name. |
| `team_layout` | `noc-inner` | The layout a team's session is created from: a name in your Zellij layout directory, or a path. |
| `icons` | `unicode` | `nerd` to use Nerd Font provider icons. |
| `poll_interval_ms` | `1000` | How often the sidebar reads `noc ls` on a timer. It also reads it whenever the registry reports a change, so this is the backup. Clamped to 250..60000. |
| `home_theme`, `away_theme` | unset | Optional pair, see below. |
| `pane_titles` | `show` | What the frames of the inner session's panes say. `name` (the shipped setting) names each pane for its machine and what runs in it: `ohm-2 · claude` for an agent, `ohm-2 · vim` for a pane started with a command, `ohm-2 · zsh` for a shell. `hide` blanks the title, which leaves a small gap in the border. `show` leaves the titles programs set. With `name` or `hide`, a title a program sets later is not shown, except while Claude is in its agent view (`←` in an attached session): that pane shows Claude's title, which tells you and the sidebar which agent it is on. |
| `inner_mode` | `normal` | `locked` (the shipped setting) starts each new inner session in Zellij's locked mode, so an agent gets every key until you unlock with `Ctrl g`. Unlocked, you can still type. `normal` starts them unlocked. |
| `group_by` | `status` | How the list is grouped when the sidebar starts: `status` (Blocked, Working, Review, Quiet) or `team` (one group per team). `v` switches while it runs. |
| `colors` | built-in | The sidebar's colours: by default a fixed dark palette (blue header, red Blocked, yellow Working, teal Review, grey Quiet). `zellij` follows your Zellij theme instead; use it on a light terminal. |
| `update_check` | `true` | `false` stops the sidebar from asking GitHub whether a newer release exists (see [Upgrading the plugin](#upgrading-the-plugin)). |
| `away_key`, `home_key` | `Ctrl Alt Shift F11`, `Ctrl Alt Shift F12` | The keys the sidebar types into the inner session to switch theme. Function keys `F1`..`F12` with any of `Ctrl`, `Alt`, `Shift`. Change them only if they collide with something. |
| `transport`, `pipe_name` | `poll`, `zellij-noc.registry` | With `transport "pipe"` the sidebar stops polling and instead takes registry snapshots sent to the Zellij pipe named by `pipe_name`: one JSON document per line, in the format `noc ls --json` prints. |

### The status line

The first row of the sidebar is the title of the Agents section. It says
how the list is grouped, `Agents (status)` or `Agents (team)`, and ends
with how many agents there are. The last row, which lists a few keys, ends
with a dot: green when connected, yellow when something needs a look (a
setting that cannot work, the inner session not running, still connecting),
red when the registry cannot be reached. An `↑` beside the dot means a
newer plugin release exists.

Click that last row, or press `i` in the sidebar, for a small box that says it
in words: the connection, any problem, the version you are running and the
newer one. Opening it with a click also checks for a newer release, as `u`
does. The click works whichever side has the keyboard. Click again, or
`Esc`, to close it.

When a setting is unusable the sidebar carries on without the affected
feature.

### Dimming the inner session

Both sessions draw a focused pane, so without help you would see two
highlighted frames. The inner session therefore changes theme as the
keyboard moves: it wears `home_theme` while it has the keyboard and
`away_theme` while the sidebar does, so only the side you are typing in
looks focused.

This is on as shipped, with the pair in `themes/noc-blue.kdl`: `noc-blue`
(Catppuccin Mocha with a blue accent) and `noc-blue-away`. It means your
session wears `noc-blue` inside the pair, whatever `theme` your `config.kdl`
names. Zellij's status bar at the bottom is painted in the theme's
background (`text_unselected`, `#1e1e2e` in `noc-blue`), while noc's tab
bar and your panes show the terminal's own; set your terminal's background
to the same colour (in Ghostty, `background = #1e1e2e`) and they match.
To turn dimming off, comment out `home_theme` and `away_theme` in
the plugin block of `noc-host.kdl`. To dim with your own theme instead:

1. In your theme file, copy your theme's block and name the copy
   `<name>-away`. In the copy, set `frame_selected`'s `base` to the same
   colour as `frame_unselected`'s `base`. Keep the two blocks in step when
   you change your theme.
2. Set `home_theme "<name>"` and `away_theme "<name>-away"` in the plugin
   block.
3. In the two key bindings at the bottom of `noc-inner.kdl`, put the same
   two names in the payloads (`payload "theme <name>-away"` and
   `payload "theme <name>"`). The sidebar types those keys into the inner
   session; each binding tells a hidden instance of the plugin there which
   theme to switch to.

### Installing the files

The script is [`zellij/install-config.sh`](../zellij/install-config.sh). It
sets a machine up the first time and upgrades it every time after: run the
same command.

Piped from GitHub it downloads the files of the **latest release** (or of
the tag or branch in `NOC_REF`), so the layouts it installs load a plugin
that is published. Run from a checkout it uses the files beside it. It
writes to `$ZELLIJ_CONFIG_DIR`, or `~/.config/zellij`:

- **`layouts/noc-host.kdl`**: the new file, with your settings. Every
  setting you had set in the plugin block is carried over (`noc_bin`,
  `colors`, `icons` and the rest), as are your session names if you changed
  them, and it tells you which. Anything else you edited in that file (the
  host session's keys, for example) is not carried over; it is in the
  `.bak`.
- **`layouts/noc-inner.kdl`**: replaced when yours is the shipped file.
  When you have edited it, yours is kept, only the plugin location in its
  two bindings is updated, and the new file is left beside it as
  `noc-inner.kdl.new` to compare.
- **`themes/noc-blue.kdl`**: replaced when it differs.

Whatever it replaces is kept beside the new file as `<name>.bak`. Nothing
else is read or written: not `config.kdl`, not your shell profile. It ends
by naming the plugin version now installed and how to restart the pair.

A setting counts as yours when it differs from what the release you had
shipped. So a default that changes in a new release reaches you, a value
you chose stays, and a default you turned off by commenting it out stays
off. The script reads the old release's layout from GitHub to tell; if it
cannot, it keeps every setting you have set.

### Settings for the inner session only

Your inner session reads `config.kdl`, like every other Zellij session you
start. To change something only while it runs beside the sidebar, put the
option in `layouts/noc-inner.kdl`, outside its `layout` block. Any option
`config.kdl` accepts works there, and it overrides `config.kdl` for the
inner session alone. Sessions started any other way never read the file.

As shipped it sets one:

```kdl
attention {
    enabled false                  // no pane status markers, inbox or notifications
}
```

Delete it to get Zellij's normal behaviour back. Do not add
`default_mode "locked"` to start locked: with it Zellij types nothing into
a pane while the session is unlocked. `inner_mode` in `noc-host.kdl` starts
the sessions locked without that. The options are read
when the inner session is created, so after a change
[end the pair](#start-and-stop) and start it again. The file's `layout` block is the inner session's first tab; it
replaces `default_layout` for that session. Each team's session is created
from this same file, so everything in it applies to them too.

### The tab bar

The first tab of `layouts/noc-inner.kdl` has noc's tab bar in place of
Zellij's: the plugin again, with `role "bar"`. It starts with the team whose
session is on show (`no-team` in `noc`), then shows the tabs as Zellij's bar
does, and ends with two buttons. A click on a tab goes to it. `+` opens a
new tab with a shell and `🤖` a new tab running `claude`, both in the
directory of the focused pane; the agent's tab closes when `claude` exits. To run something else, set
`agent_command` in the bar's block (`agent_command "claude --model
opus"`). For Zellij's own bar, put back
`plugin location="tab-bar"`.

An agent started in a team's session joins that team: the sidebar sees a
new agent in no team whose terminal is in `noc--<team>` and runs
`noc team set <team> <id>` for it. That covers the `🤖` button and
`claude` (or `codex`) typed in any pane of the session. It happens once,
within half a minute of the agent's first appearance, so taking an agent
out of the team afterwards sticks. Agents started with `noc spawn` have no
terminal and take their team from `--team`.

The host session's own options are at the bottom of `layouts/noc-host.kdl`.

### Upgrading the plugin

Zellij downloads a plugin URL once and then keeps using its cached copy, so
a "latest" URL would never upgrade, and Zellij never says that a newer
plugin exists. The URL therefore names the version, and the sidebar does
the telling: when a release newer than the loaded plugin is out, an `↑`
appears beside the dot on its last row, and the status box (click that
row, or `i`) names both versions.

```
[?] keys  [D]etails  [d] window  ↑ ●
```

It finds out by asking GitHub, with `curl`, where the repository's "latest
release" link points: once when the sidebar starts and every six hours
after. Press `u` in the sidebar, or click the dot's row to open the status
box, to check at once; it answers on the status line (`v0.1.2 is available`, or that yours is the latest). Nothing is
downloaded. If `curl` or the network is missing, no
marker shows. `update_check "false"` turns the check off.

To upgrade, run the setup script again (it installs the latest release's
layouts and keeps your settings, see
[Installing the files](#installing-the-files)), then [end the pair](#start-and-stop) and
start it again:

```sh
curl -fsSL https://raw.githubusercontent.com/ahparikh/noc/main/zellij/install-config.sh | bash
```

Because the plugin's location changed, Zellij asks for its permissions once
more. By hand, the same upgrade is changing the version in the plugin URL,
which appears once in `noc-host.kdl` and twice in `noc-inner.kdl`.

To avoid the download and the repeated prompt, download `zellij-noc.wasm`
from the release to a fixed path and use `location="file:/that/path"`.

### Keys that should work from the sidebar

While the sidebar has the keyboard, your inner session's keys go to the
sidebar, not to the inner session. If you want some of them (say, your
new-tab key) to work from there too, bind them in `layouts/noc-host.kdl` to
hand the keyboard back and type the key:

```kdl
bind "Alt t" { FocusPreviousPane; Write 27 116; }   // ESC t
```

## How it works

- **One plugin, four roles in use.** The same file runs as the sidebar, as the
  floating details window, as a hidden relay in each inner session, and as
  each inner session's tab bar.
- **The relay tells the sidebar what the inner session is doing.** A plugin
  can only see and act on its own session. The relay sees every change of
  pane, tab and focus in its session as it happens and sends it to the
  sidebar, which starts the relay itself. It also switches the themes.
- **The relay moves you between sessions.** To show another team's session the
  sidebar asks the relay of the one on show to switch its client there.
  Zellij does that inside the running client, so nothing detaches, and
  creates the session when it is not running. Zellij tells the sidebar
  which session is in the guest pane, so it knows when you have arrived
  and where you are if you move yourself.
- **The inner session is driven over the Zellij CLI.** The sidebar opens and
  focuses agents there with `zellij --session noc action …` and `zellij run`.
- **The guest pane is a small shell loop**, written out in the layout. It
  creates the inner session on first start, attaches to it again whenever
  its client exits, or to a team's session when
  the inner session has ended, and ends the host session when none is left.
  When the client exited because you detached, the sidebar detaches the
  host too.
- **The registry is read through the CLI only**: `noc ls --json --all`,
  `noc search --json` and `noc show --json`. Opening an agent runs `noc attach <id>`; rename, stop and respawn
  run `noc rename`, `noc stop` and `noc respawn`. The sidebar shows only what those
  commands print: nothing in it comes from anywhere but noc.
- **The registry says when it changed.** The sidebar keeps one `noc watch`
  running and reads the registry the moment it reports a change. It also
  reads it every `poll_interval_ms`, so a watcher that stops costs speed,
  not correctness.
- **Permissions.** The plugin asks for six: read and change application
  state, open panes, reconfigure (the relay's theme switch), run commands,
  and message other plugins.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Sidebar shows a permission prompt and nothing else | Move the keyboard to it (`Alt m`) and answer `y`. |
| `noc server is not running` | Run `noc server --bg`. The sidebar reconnects by itself. |
| A red dot; the status box says `disconnected · …` naming an executable | Zellij cannot find `noc`. Set `noc_bin` to its absolute path. |
| The guest pane says `Waiting for the noc sidebar` | The sidebar starts the inner session once it has its permissions. Answer `y` in the sidebar, or press Enter in the guest pane to start without it. |
| A yellow dot; the status box says `inner session "noc" is not running` | The guest pane's loop is not attached. Check that `guest_session` matches `inner=` in the layout. |
| The inner session's status bar looks unfocused | Press `Alt m` twice. The sidebar tells the inner client it has the keyboard each time it comes back. |
| Unlocked (`Ctrl g`), nothing you type reaches the pane | `layouts/noc-inner.kdl` still has `default_mode "locked"`, as 0.3.0 shipped it. Delete the line, set `inner_mode "locked"` in `noc-host.kdl`, then [end the pair](#start-and-stop) and start it again. |
| The inner theme does not change | Both `home_theme` and `away_theme` must be set in `noc-host.kdl`, the bindings in `noc-inner.kdl` must name the same two themes, and both themes must exist. |
| The pair starts and ends at once | `layouts/noc-inner.kdl` is missing from `~/.config/zellij/layouts/`, so the inner session cannot be created. |
| A new plugin version is not picked up | The URL in `noc-host.kdl` still names the old version. |
| `↑ vX.Y.Z` stays after upgrading | The pair was not restarted ([end it](#start-and-stop), then the start line), so the old plugin is still running. |
