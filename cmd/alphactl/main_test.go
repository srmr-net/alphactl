package main

import (
	"bytes"
	"encoding/json"
	"testing"

	"alphactl/internal/version"
)

func TestVersionOutput(t *testing.T) {
	prev := version.Version
	version.Version = "0.2.0"
	t.Cleanup(func() { version.Version = prev })

	t.Run("plain subcommand", func(t *testing.T) {
		var out, errBuf bytes.Buffer
		if err := runArgs([]string{"version"}, &out, &errBuf); err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if got, want := out.String(), "alphactl 0.2.0 (api 1)\n"; got != want {
			t.Fatalf("got %q, want %q", got, want)
		}
	})

	t.Run("json subcommand", func(t *testing.T) {
		var out, errBuf bytes.Buffer
		if err := runArgs([]string{"--json", "version"}, &out, &errBuf); err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		var info version.Info
		if err := json.Unmarshal(out.Bytes(), &info); err != nil {
			t.Fatalf("invalid json %q: %v", out.String(), err)
		}
		if info.Version != "0.2.0" || info.API != 1 {
			t.Fatalf("got %+v, want {Version:0.2.0 API:1}", info)
		}
	})

	t.Run("flag", func(t *testing.T) {
		var out, errBuf bytes.Buffer
		if err := runArgs([]string{"--version"}, &out, &errBuf); err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if got, want := out.String(), "alphactl 0.2.0 (api 1)\n"; got != want {
			t.Fatalf("got %q, want %q", got, want)
		}
	})

	t.Run("flag rejects extra args", func(t *testing.T) {
		var out, errBuf bytes.Buffer
		if err := runArgs([]string{"--version", "status"}, &out, &errBuf); err == nil {
			t.Fatal("expected error for extra arguments with --version")
		}
	})
}
