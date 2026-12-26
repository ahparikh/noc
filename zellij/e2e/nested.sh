#!/usr/bin/env bash
# End-to-end check of the nested pair, headless.
#
# Starts `dev.sh --fake` (this checkout's plugin, the fake noc) under its own
# session names inside a detached tmux, drives it with real key presses, and
# checks what Zellij reports. Needs zellij, tmux and jq, and a built plugin
# (`make zellij`). It never touches ~/.config/zellij or the daily sessions.
#
# The plugin's permissions must already be granted for the build path: run
# `make dev` once and answer the prompt in the sidebar. The script fails with
# a clear message when they are not. With NOC_E2E_GRANT=1 it answers the
# prompt itself, by pressing y in the sidebar, and starts the pair again:
# for throwaway machines where nobody is there to answer.
#
# usage: nested.sh           run every check
#        nested.sh --keep    leave the pair running afterwards (tmux attach -t noc-e2e-tmux)
set -uo pipefail

ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export NOC_DEV_NAME="${NOC_DEV_NAME:-noc-e2e}"
INNER="$NOC_DEV_NAME"
HOST="$INNER-host"
TMUX_SESSION="$INNER-tmux"
KEEP=0
[ "${1:-}" = "--keep" ] && KEEP=1

for tool in zellij tmux jq; do
	command -v "$tool" >/dev/null 2>&1 || {
		echo "nested.sh: $tool is required" >&2
		exit 2
	}
done

z() { env -u ZELLIJ -u ZELLIJ_SESSION_NAME -u ZELLIJ_PANE_ID zellij "$@"; }
keys() { tmux send-keys -t "$TMUX_SESSION" "$@"; }
screen() { tmux capture-pane -p -t "$TMUX_SESSION"; }

alive() {
	{ z list-sessions --no-formatting 2>/dev/null || true; } |
		awk -v n="$1" '$1 == n && $0 !~ /EXITED/ { found = 1 } END { exit !found }'
}

# wait_for SECONDS COMMAND...: poll until the command succeeds.
wait_for() {
	local limit="$1" i
	shift
	for ((i = 0; i < limit * 4; i++)); do
		"$@" >/dev/null 2>&1 && return 0
		sleep 0.25
	done
	return 1
}

panes() { z --session "$1" action list-panes --all --json 2>/dev/null; }
clients() { z --session "$1" action list-clients 2>/dev/null | tail -n +2 | grep -c . || true; }

# The pane holding the host session's keyboard: "P<id>" or "T<id>".
host_focus() {
	panes "$HOST" | jq -r '
		(map(select(.is_focused and (.is_suppressed | not) and .is_floating)) | first) //
		(map(select(.is_focused and (.is_suppressed | not))) | first) //
		empty | (if .is_plugin then "P" else "T" end) + (.id | tostring)'
}
host_focus_is() { [ "$(host_focus)" = "$1" ]; }
host_focus_kind() { case "$(host_focus)" in "$1"*) return 0 ;; *) return 1 ;; esac }

inner_tab_count() { z --session "$INNER" action list-tabs 2>/dev/null | tail -n +2 | grep -c . || true; }
inner_has_tab() { z --session "$INNER" action list-tabs 2>/dev/null | grep -q "$1"; }

# The colour of the inner session's frame at its top edge: the character of
# screen row 2 just right of the sidebar's 38 columns and the frame's corner.
# That is the focused pane's frame, the colour the away theme changes; the
# tab bar on row 1 is drawn in ribbon colours, which both themes share.
bar_colour() {
	tmux capture-pane -p -e -t "$TMUX_SESSION" | sed -n 2p | perl -CS -ne '
		my ($col, $fg) = (0, "");
		while (/\G(?:\e\[([0-9;:]*)m|(.))/gs) {
			if (defined $1) {
				my $p = $1;
				$fg = "" if $p eq "" || $p =~ /(^|;)(0|39)(;|$)/;
				$fg = $1 if $p =~ /(38;2;\d+;\d+;\d+)/;
			} else {
				if ($col == 39) { print "$fg\n"; exit }
				$col++;
			}
		}'
}

# The tab bar of the session on show starts with this team ("no-team" for the
# inner session).
bar_says() { tmux capture-pane -p -t "$TMUX_SESSION" | sed -n 1p | grep -q -E -- "^ $1 "; }
session_has_client() { [ "$(clients "$1")" = 1 ]; }
session_tab_count() { z --session "$1" action list-tabs 2>/dev/null | tail -n +2 | grep -c . || true; }
# open_match TEXT: search the sidebar for TEXT and open the first match.
open_match() {
	keys M-m
	wait_for 5 host_focus_is "$SIDEBAR"
	keys /
	sleep 0.3
	keys "$1"
	keys Enter
	wait_for 8 sh -c "tmux capture-pane -p -t '$TMUX_SESSION' | grep -q '1 match'"
	keys g g
	sleep 0.3
	keys Enter
	wait_for 5 host_focus_is "$GUEST"
	# End the search, and leave the keyboard in the inner session.
	keys M-m
	wait_for 5 host_focus_is "$SIDEBAR"
	keys Escape
	sleep 0.5
	keys M-m
	wait_for 5 host_focus_is "$GUEST"
}

FAILED=0
ok() { printf 'ok    %s\n' "$1"; }
fail() {
	printf 'FAIL  %s\n' "$1"
	FAILED=$((FAILED + 1))
}
check() {
	local name="$1"
	shift
	if "$@"; then ok "$name"; else fail "$name"; fi
}

cleanup() {
	if [ "$KEEP" = 0 ]; then
		tmux kill-session -t "$TMUX_SESSION" 2>/dev/null || true
		"$ROOT/dev.sh" stop
	fi
}
trap cleanup EXIT

# Zellij 0.46 opens a welcome screen in new sessions until it is told not
# to show it again. Esc dismisses it, exactly as pressing Esc yourself would.
dismiss_welcome() {
	local i
	for i in 1 2 3 4; do
		if z --session "$HOST" action list-clients 2>/dev/null | grep -q 'zellij:configuration' ||
			z --session "$INNER" action list-clients 2>/dev/null | grep -q 'zellij:configuration'; then
			keys Escape
			sleep 1.5
		else
			return 0
		fi
	done
}

start_pair() {
	tmux kill-session -t "$TMUX_SESSION" 2>/dev/null || true
	"$ROOT/dev.sh" stop
	tmux new-session -d -s "$TMUX_SESSION" -x 170 -y 45
	keys "env -u ZELLIJ -u ZELLIJ_SESSION_NAME -u ZELLIJ_PANE_ID NOC_DEV_NAME=$INNER '$ROOT/dev.sh' --fake start" Enter
}

# ---- start ----
"$ROOT/dev.sh" --fake render >/dev/null || exit 2

# The prompt wraps in the narrow sidebar, so look for its last line.
prompting() { screen | grep -q -F 'Allow? (y/n)'; }
not_prompting() { ! prompting; }

# The host session comes first: the guest pane starts the inner session
# only once the sidebar, with its permissions, says so.
start_host() {
	start_pair
	if ! wait_for 30 alive "$HOST"; then
		echo "nested.sh: the host session did not start; last screen:" >&2
		screen | tail -n 15 >&2
		exit 1
	fi
	sleep 2
	dismiss_welcome
}
start_host

# Answer the prompt as a person would: move to the sidebar and press y.
# Zellij records the grant itself. The pair is then started again, so the
# checks begin from the state a granted plugin starts in.
if prompting && [ "${NOC_E2E_GRANT:-}" = 1 ]; then
	echo "nested.sh: granting the plugin's permissions (NOC_E2E_GRANT=1)" >&2
	z --session "$HOST" action move-focus left
	sleep 0.5
	keys y
	wait_for 10 not_prompting
	start_host
fi

if prompting; then
	echo "nested.sh: the plugin is waiting for its permissions." >&2
	echo "Run 'make dev' once, answer the prompt in the sidebar with y, then run this again," >&2
	echo "or set NOC_E2E_GRANT=1 to have this script answer it." >&2
	exit 1
fi

if ! wait_for 30 alive "$INNER"; then
	echo "nested.sh: the sidebar did not start the inner session; last screen:" >&2
	screen | tail -n 15 >&2
	exit 1
fi
sleep 2
dismiss_welcome

SIDEBAR="P$(panes "$HOST" | jq -r 'map(select(.is_plugin and (.is_floating | not) and (.is_suppressed | not) and ((.plugin_url // "") | test("zellij-noc")))) | first | .id')"
GUEST="T$(panes "$HOST" | jq -r 'map(select((.is_plugin | not) and (.is_floating | not))) | first | .id')"

# ---- 1. the pair ----
check "host session has the sidebar and one guest pane" \
	[ "$SIDEBAR" != "Pnull" -a "$GUEST" != "Tnull" ]
check "sidebar lists the registry's agents" \
	wait_for 10 sh -c "tmux capture-pane -p -t '$TMUX_SESSION' | grep -q -E 'Agents \(status\) ─+ 2│'"
check "the sidebar runs a registry watcher" \
	wait_for 10 pgrep -f -- "zellij-noc-registry-watch=$HOST\$"
check "guest pane keeps exactly one client on the inner session" \
	[ "$(clients "$INNER")" = 1 ]
check "the keyboard starts in the inner session" wait_for 5 host_focus_is "$GUEST"
# noc-inner.kdl puts noc's bar in place of Zellij's.
check "inner session's tab bar is noc's, with the agent button" \
	wait_for 10 sh -c "tmux capture-pane -p -t '$TMUX_SESSION' | sed -n 1p | grep -q -F '🤖'"
check "the inner session's tab bar names no team" bar_says no-team
# A left click on "+", which is drawn 11 columns from the right edge.
TABS_BEFORE="$(inner_tab_count)"
PLUS=$(($(tmux display-message -p -t "$TMUX_SESSION" '#{pane_width}') - 8))
keys -l "$(printf '\033[<0;%d;1M\033[<0;%d;1m' "$PLUS" "$PLUS")"
more_tabs() { [ "$(inner_tab_count)" = "$((TABS_BEFORE + 1))" ]; }
check "a click on + opens a new tab" wait_for 5 more_tabs
z --session "$INNER" action close-tab >/dev/null 2>&1

# The inner session starts locked (inner_mode in the host layout): Zellij's
# own Ctrl-t n opens no tab. Unlocked with Ctrl-g, it still types what
# Zellij does not bind into the pane.
screen_says() { tmux capture-pane -p -t "$TMUX_SESSION" | grep -q -F -- "$1"; }
TABS_LOCKED="$(inner_tab_count)"
keys C-t
sleep 0.3
keys n
sleep 1
check "the inner session starts locked" [ "$(inner_tab_count)" = "$TABS_LOCKED" ]
keys C-u
keys C-g
sleep 0.5
keys 'echo typed-$((40+2))' Enter
check "unlocked, the inner session still types into its pane" wait_for 5 screen_says 'typed-42'
keys C-g
sleep 0.5
keys clear Enter

# ---- 2. keyboard hand-off and the theme relay ----
HOME_COLOUR="$(bar_colour)"
keys M-m
check "Alt-m gives the keyboard to the sidebar" wait_for 5 host_focus_is "$SIDEBAR"
sleep 1.5
AWAY_COLOUR="$(bar_colour)"
check "inner session wears the away theme while the sidebar has the keyboard" \
	[ -n "$AWAY_COLOUR" -a "$AWAY_COLOUR" != "$HOME_COLOUR" ]
keys M-m
check "Alt-m gives the keyboard back" wait_for 5 host_focus_is "$GUEST"
sleep 1.5
check "inner session returns to its home theme" [ "$(bar_colour)" = "$HOME_COLOUR" ]

# ---- 3. opening an agent in the inner session ----
TABS_BEFORE="$(inner_tab_count)"
keys M-m
wait_for 5 host_focus_is "$SIDEBAR"
keys Enter # open the Quiet section
sleep 0.7
keys j # first agent
sleep 0.3
keys Enter
check "Enter opens the agent in a new inner tab named after it" wait_for 10 inner_has_tab 'E2E agent'
check "the new tab runs noc attach for that agent" \
	wait_for 5 sh -c "env -u ZELLIJ -u ZELLIJ_SESSION_NAME zellij --session '$INNER' action list-panes --all --json | jq -e 'any(.[]; (.terminal_command // \"\") | test(\"attach agent-e2e\"))'"
check "the keyboard follows into the inner session" wait_for 5 host_focus_is "$GUEST"
TABS_OPEN="$(inner_tab_count)"
check "exactly one tab was added" [ "$TABS_OPEN" = "$((TABS_BEFORE + 1))" ]

sleep 1.5 # let the sidebar follow the inner focus onto that agent
keys M-m
wait_for 5 host_focus_is "$SIDEBAR"
keys Enter
wait_for 5 host_focus_is "$GUEST"
sleep 1
check "Enter on an agent that is already open focuses it instead of opening a copy" \
	[ "$(inner_tab_count)" = "$TABS_OPEN" ]

# The registry gives the agent another name: its tab follows, both ways.
RENAMED="$ROOT/target/e2e/agents.json"
mkdir -p "$ROOT/target/e2e"
"$ROOT/e2e/fake-noc" ls | sed 's/"name":"E2E agent"/"name":"Renamed agent"/' >"$RENAMED.tmp"
mv "$RENAMED.tmp" "$RENAMED"
check "the tab is renamed when the agent's name changes" wait_for 10 inner_has_tab 'Renamed agent'
rm -f "$RENAMED"
wait_for 10 inner_has_tab 'E2E agent' || true

# An agent attached by hand: a plain shell tab whose command names the
# agent's native session. `cat -` just waits on the terminal.
z --session "$INNER" action new-tab >/dev/null
sleep 1
z --session "$INNER" action write-chars 'cat - 5e55a2b0'
z --session "$INNER" action write 13
check "a tab whose shell runs a command naming an agent is named after it" \
	wait_for 15 inner_has_tab 'Second agent'
z --session "$INNER" action close-tab
sleep 1.5 # let the sidebar follow the inner focus back

# ---- 4. details window ----
keys M-m
wait_for 5 host_focus_is "$SIDEBAR"
keys d
check "d opens the floating details window" \
	wait_for 8 sh -c "env -u ZELLIJ -u ZELLIJ_SESSION_NAME zellij --session '$HOST' action list-panes --all --json | jq -e 'any(.[]; .is_plugin and .is_floating and (.title | test(\"E2E agent\")))'"
keys q
check "q closes it" \
	wait_for 5 sh -c "env -u ZELLIJ -u ZELLIJ_SESSION_NAME zellij --session '$HOST' action list-panes --all --json | jq -e 'any(.[]; .is_plugin and .is_floating and (.is_suppressed | not)) | not'"

# It was opened from the sidebar, so the keyboard goes back there.
check "and the keyboard is back in the sidebar" wait_for 5 host_focus_is "$SIDEBAR"

# ---- 5. search ----
keys /
sleep 0.3
keys second
# While it is typed the status line is the prompt; Enter keeps the search and
# brings the count back.
keys Enter
check "/ lists the agents that match what is typed" \
	wait_for 8 sh -c "tmux capture-pane -p -t '$TMUX_SESSION' | grep -q '1 match'"
keys Escape
check "Esc ends the search" \
	wait_for 8 sh -c "tmux capture-pane -p -t '$TMUX_SESSION' | grep -q -E 'Agents \(status\) ─+ 2│'"
keys M-m
wait_for 5 host_focus_is "$GUEST"

# ---- 6. hide and show the sidebar ----
fullscreen() { z --session "$HOST" action list-tabs --all --json 2>/dev/null | jq -e "any(.[]; .is_fullscreen_active == $1)" >/dev/null; }
keys M-o
check "Alt-o hides the sidebar" wait_for 5 fullscreen true
keys M-o
check "Alt-o shows it again" wait_for 5 fullscreen false

# ---- 7. sessions: a team's agents open in the team's own inner session ----
TEAM_SESSION="$INNER--auth"
TEAMS="$ROOT/target/e2e/agents.json"
"$ROOT/e2e/fake-noc" ls | sed 's/"name":"Second agent"/"name":"Second agent","team":"auth"/' >"$TEAMS.tmp"
mv "$TEAMS.tmp" "$TEAMS"
sleep 1.5 # let the sidebar read the team
open_match second
check "Enter on a team's agent creates the team's session" wait_for 10 alive "$TEAM_SESSION"
check "the guest pane's client moves to that session" wait_for 10 session_has_client "$TEAM_SESSION"
check "the tab bar names the team" wait_for 5 bar_says auth
check "the agent has a tab in its team's session" \
	wait_for 10 sh -c "env -u ZELLIJ -u ZELLIJ_SESSION_NAME zellij --session '$TEAM_SESSION' action list-tabs | grep -q 'Second agent'"
session_is_all_agents() { [ "$(session_tab_count "$TEAM_SESSION")" = 1 ]; }
check "the tab the session was created with is closed" wait_for 10 session_is_all_agents
keys C-t
sleep 0.3
keys n
sleep 1
check "the team's session starts locked too" session_is_all_agents
check "the inner session keeps running, with no client" \
	sh -c "$(declare -f z alive clients); alive '$INNER' && [ \"\$(clients '$INNER')\" = 0 ]"
check "the keyboard is in the session" host_focus_is "$GUEST"

open_match e2e
check "an agent in no team opens in the inner session" wait_for 10 session_has_client "$INNER"
check "whose tab bar names no team" wait_for 5 bar_says no-team
check "the team's session keeps its tab" [ "$(session_tab_count "$TEAM_SESSION")" = 1 ]
check "the agent that was already open there got no second tab" [ "$(inner_tab_count)" = "$TABS_OPEN" ]

# Back and forth: whatever the relay says in a session's first moments, an
# agent that is open is found, and each session keeps one relay.
for _ in 1 2 3 4; do
	open_match second
	wait_for 10 session_has_client "$TEAM_SESSION"
	open_match e2e
	wait_for 10 session_has_client "$INNER"
done
sleep 1
check "going back and forth opens no second tab in the team's session" [ "$(session_tab_count "$TEAM_SESSION")" = 1 ]
check "nor in the inner session" [ "$(inner_tab_count)" = "$TABS_OPEN" ]
relays() { panes "$1" | jq '[.[] | select(.is_plugin and .is_suppressed and ((.plugin_url // "") | test("zellij-noc")))] | length'; }
check "the team's session has one relay" [ "$(relays "$TEAM_SESSION")" = 1 ]
check "the inner session has one relay" [ "$(relays "$INNER")" = 1 ]

# `o` on a team's heading shows the team's session.
keys M-m
wait_for 5 host_focus_is "$SIDEBAR"
keys v # group by team
sleep 0.5
# The team's only agent is Quiet, so the team rests behind the last row.
check "a team with no agent at work is listed under Quiet teams" \
	sh -c "tmux capture-pane -p -t '$TMUX_SESSION' | grep -q '▸ Quiet teams  1'"
keys G
sleep 0.3
keys Enter # open the row
sleep 0.5
keys j # the team's heading
sleep 0.3
keys o
check "o on a team heading shows the team's session" wait_for 10 session_has_client "$TEAM_SESSION"
check "and gives it the keyboard" wait_for 5 host_focus_is "$GUEST"
keys M-m
wait_for 5 host_focus_is "$SIDEBAR"
keys v
sleep 0.3
keys M-m
wait_for 5 host_focus_is "$GUEST"

# The session on show ends: Zellij moves the client back, and the sidebar
# follows it, which opening the agent again shows.
z kill-session "$TEAM_SESSION" >/dev/null 2>&1
check "when the session on show ends, the guest pane shows the inner session" \
	wait_for 10 session_has_client "$INNER"
sleep 1
open_match second
check "and the team's session is made again when its agent is opened" wait_for 10 session_has_client "$TEAM_SESSION"

# The Teams section lists what is running, moves between them and ends
# a team's.
check "the sidebar lists the running sessions, the one on show marked" \
	wait_for 5 sh -c "tmux capture-pane -p -t '$TMUX_SESSION' | grep -A 2 -E '▾ Teams ─+ 2│' | grep -q '→ auth'"
keys M-m
wait_for 5 host_focus_is "$SIDEBAR"
keys Tab
sleep 0.3
keys G # the last row: the inner session
sleep 0.3
keys Enter
check "Enter on a session's row shows that session" wait_for 10 session_has_client "$INNER"
check "and hands it the keyboard" wait_for 5 host_focus_is "$GUEST"
sessions_mark() { tmux capture-pane -p -t "$TMUX_SESSION" | grep -A 2 -E '▾ Teams ─+ 2│' | grep -q -- "→ $1"; }
check "the section marks the inner session" wait_for 5 sessions_mark no-team
keys 'M-]'
check "Alt-] shows the next running session" wait_for 10 session_has_client "$TEAM_SESSION"
check "and it has the keyboard" wait_for 5 host_focus_is "$GUEST"
check "and the section marks the team's session" wait_for 5 sessions_mark auth
keys 'M-['
check "Alt-[ shows the previous one, wrapping around" wait_for 10 session_has_client "$INNER"
check "and the section marks the inner session again" wait_for 5 sessions_mark no-team
keys M-m
wait_for 5 host_focus_is "$SIDEBAR"
keys Tab
sleep 0.3
keys g g # the first row: the team's session
sleep 0.3
rm -f "$ROOT/target/e2e/spawns.log"
keys a
check "a on a team's row asks where a new agent should work" wait_for 5 screen_says "New agent in auth"
keys Enter
check "a on a team's row starts an agent that opens in the team's session" \
	wait_for 10 sh -c "env -u ZELLIJ -u ZELLIJ_SESSION_NAME zellij --session '$TEAM_SESSION' action list-tabs | grep -q 'Spawned agent'"
check "in a worktree of its own, with no prompt" \
	grep -q -x -- "spawn --no-prompt --team auth --dir /tmp --worktree" "$ROOT/target/e2e/spawns.log"
wait_for 5 host_focus_is "$GUEST"
keys M-m
wait_for 5 host_focus_is "$SIDEBAR"
keys Tab
sleep 0.3
keys g g
sleep 0.3
keys x
sleep 0.3
keys y
session_gone() { ! alive "$TEAM_SESSION"; }
check "x on a team session's row ends it, once confirmed" wait_for 10 session_gone
check "and the section lists the inner session alone" \
	wait_for 5 sh -c "tmux capture-pane -p -t '$TMUX_SESSION' | grep -q -E '▾ Teams ─+ 1│'"
keys M-m
wait_for 5 host_focus_is "$GUEST"

# Back to the inner session for the rest, without the team.
open_match e2e
wait_for 10 session_has_client "$INNER"
z kill-session "$TEAM_SESSION" >/dev/null 2>&1
rm -f "$TEAMS"
sleep 1.5

# ---- 8. detach, attach, end together ----
host_clients() { z --session "$HOST" action list-clients 2>/dev/null | tail -n +2 | grep -c . || true; }
host_has_clients() { [ "$(host_clients)" = "$1" ]; }
start_again() {
	keys "env -u ZELLIJ -u ZELLIJ_SESSION_NAME -u ZELLIJ_PANE_ID NOC_DEV_NAME=$INNER '$ROOT/dev.sh' --fake start" Enter
}
# The inner session starts locked (noc-inner.kdl), so its keys are Ctrl-g
# away. Detaching inside it (Ctrl-g, then its own Ctrl-o d) leaves both:
# the sidebar detaches the host, and the guest pane attaches again.
keys C-g
sleep 0.5
keys C-o
sleep 0.5
keys d
check "detaching the inner session's client detaches the host too" wait_for 8 host_has_clients 0
check "and the guest pane attaches to the inner session again" wait_for 8 session_has_client "$INNER"
start_again
wait_for 10 host_has_clients 1
sleep 2

keys M-d
check "Alt-d detaches the host client" wait_for 5 sh -c "[ \"\$(env -u ZELLIJ -u ZELLIJ_SESSION_NAME zellij --session '$HOST' action list-clients | tail -n +2 | grep -c .)\" = 0 ]"
check "both sessions keep running" sh -c "$(declare -f z alive); alive '$HOST' && alive '$INNER'"
check "the inner client stays attached in the guest pane" [ "$(clients "$INNER")" = 1 ]
keys "env -u ZELLIJ -u ZELLIJ_SESSION_NAME -u ZELLIJ_PANE_ID NOC_DEV_NAME=$INNER '$ROOT/dev.sh' --fake start" Enter
check "starting again attaches to the running pair" wait_for 10 sh -c "[ \"\$(env -u ZELLIJ -u ZELLIJ_SESSION_NAME zellij --session '$HOST' action list-clients | tail -n +2 | grep -c .)\" = 1 ]"

# Zellij still calls the guest pane focused, for the client that detached.
# The sidebar must not take that for the keyboard being there.
sleep 2
keys M-m
wait_for 5 host_focus_is "$SIDEBAR"
sleep 3 # longer than the grab window
check "the sidebar keeps the keyboard after a detach and re-attach" host_focus_is "$SIDEBAR"
check "and the inner session wears the away theme" [ "$(bar_colour)" = "$AWAY_COLOUR" ]
keys M-m
wait_for 5 host_focus_is "$GUEST"

if [ "$KEEP" = 0 ]; then
	# With a team's session running beside the inner one, on show.
	"$ROOT/e2e/fake-noc" ls | sed 's/"name":"Second agent"/"name":"Second agent","team":"auth"/' >"$TEAMS.tmp"
	mv "$TEAMS.tmp" "$TEAMS"
	sleep 1.5
	open_match second
	wait_for 10 session_has_client "$TEAM_SESSION"
	sleep 1
	open_match e2e
	wait_for 10 session_has_client "$INNER"
	sleep 1
	z kill-session "$INNER" >/dev/null 2>&1
	check "the host outlives the inner session while a team's session runs" \
		wait_for 10 session_has_client "$TEAM_SESSION"
	check "and the sidebar follows to that session" wait_for 5 sessions_mark auth
	z kill-session "$TEAM_SESSION" >/dev/null 2>&1
	rm -f "$TEAMS"
	host_gone() { ! alive "$HOST"; }
	check "ending the last inner session ends the host session" wait_for 10 host_gone
	start_again
	wait_for 30 session_has_client "$INNER"
	z kill-session "$HOST" >/dev/null 2>&1
	inner_gone() { ! alive "$INNER"; }
	check "ending the host session ends every inner session" wait_for 10 inner_gone
fi

echo
if [ "$FAILED" = 0 ]; then
	echo "nested: all checks passed"
else
	echo "nested: $FAILED check(s) failed"
	exit 1
fi
