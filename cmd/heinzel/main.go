// Command heinzel picks GitHub issues that are ready for an agent and fires
// Claude Code sessions to work them. Its commands are in internal/cli.
package main

import (
	"log/slog"
	"os"

	"github.com/spikebaylor/heinzel/internal/cli"
)

// version is set at build time with -ldflags "-X main.version=...".
var version = "dev"

func main() {
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout, nil)))
	os.Exit(cli.Run(os.Args[1:], cli.Env{Version: version, Stdout: os.Stdout, Stderr: os.Stderr}))
}
