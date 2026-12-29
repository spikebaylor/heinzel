// Package cli is heinzel's command line: main hands it the arguments and it
// runs the command they name. Commands are added here as the phases land; for
// now there is only version.
package cli

import (
	"fmt"
	"io"
)

// Env is what a command runs with, so tests can pass their own.
type Env struct {
	Version string // baked in at build time; "dev" for a plain go build
	Stdout  io.Writer
	Stderr  io.Writer
}

const usage = `usage: heinzel <command>

commands:
  version   print heinzel's version
  help      print this message
`

// Run runs the command named by args and returns the process's exit code:
// 0 on success, 2 for a usage error.
func Run(args []string, env Env) int {
	if len(args) == 0 {
		fmt.Fprint(env.Stderr, usage)
		return 2
	}
	switch args[0] {
	case "version", "--version", "-v":
		fmt.Fprintln(env.Stdout, "heinzel", env.Version)
		return 0
	case "help", "--help", "-h":
		fmt.Fprint(env.Stdout, usage)
		return 0
	default:
		fmt.Fprintf(env.Stderr, "heinzel: unknown command %q\n\n%s", args[0], usage)
		return 2
	}
}
