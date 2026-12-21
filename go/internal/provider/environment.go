package provider

import (
	"slices"
	"strings"
)

// placeVariables say which terminal, and which noc agent, a command was run
// from.
var placeVariables = []string{
	"NOC_AGENT_ID",
	"ZELLIJ",
	"ZELLIJ_PANE_ID",
	"ZELLIJ_SESSION_ID",
	"ZELLIJ_SESSION_NAME",
}

// PlacelessEnvironment is env without the variables that say where a command
// was run from. A provider command that may start the provider's daemon gets
// this: the daemon keeps the environment it was started with and hands it to
// every session it runs, none of which is in that place.
func PlacelessEnvironment(env []string) []string {
	return slices.DeleteFunc(slices.Clone(env), func(entry string) bool {
		name, _, _ := strings.Cut(entry, "=")
		return slices.Contains(placeVariables, name)
	})
}
