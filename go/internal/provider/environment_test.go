package provider

import (
	"slices"
	"testing"
)

func TestPlacelessEnvironment(t *testing.T) {
	env := []string{
		"PATH=/bin", "ZELLIJ=0", "ZELLIJ_SESSION_NAME=noc--web", "ZELLIJ_PANE_ID=1",
		"ZELLIJ_SESSION_ID=abc", "ZELLIJ_CONFIG_DIR=/z", "NOC_AGENT_ID=a1", "NOC_SOCKET=/s",
	}
	before := slices.Clone(env)
	want := []string{"PATH=/bin", "ZELLIJ_CONFIG_DIR=/z", "NOC_SOCKET=/s"}
	if got := PlacelessEnvironment(env); !slices.Equal(got, want) {
		t.Fatalf("got %q, want %q", got, want)
	}
	if !slices.Equal(env, before) {
		t.Fatalf("the caller's environment was changed: %q", env)
	}
}
