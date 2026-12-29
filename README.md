# Heinzel

Heinzel picks GitHub issues that are ready for an agent, fires Claude Code
sessions to implement and review them, and follows each job to its pull
request. It's named for the Heinzelmännchen of Cologne, the house spirits who
finished the town's work overnight.

It runs on one VM as a systemd service and keeps its own record in SQLite;
GitHub labels stay the source of truth. It shares Wanderleaf's stack and repo
setup, so both repos work the same way for people, agents and CI.

## What's in it

| Path | What it is |
|---|---|
| `cmd/heinzel`, `internal/` | The Go service. `main` sets up `slog` JSON logs and hands off to `internal/cli`. |
| `justfile` | Every check and build. CI calls these recipes and nothing else. |
| `tools/go.mod` | Pinned dev tools (golangci-lint, gotestsum, svu), run with `go tool`. `tools/actionlint/go.mod` pins actionlint, which lints the workflows, on its own because its YAML library clashes with golangci-lint's. |
| `scripts/` | `step.sh` (bounded output per step), `coverage.sh` (the coverage floor) and `version.sh` (the next version, from conventional commits). |
| `AGENTS.md` | Instructions for AI agents (`CLAUDE.md` imports it). |
| `.claude/` | Claude Code settings: a session-start hook that installs just in cloud sessions, and a hook that formats Go files as they're written. |
| `docs/adr/` | Why it's built this way: the decisions to keep, or change deliberately. |

## Prerequisites

Go (version in `go.mod`) and [just](https://just.systems). The Go dev tools
need nothing installed: `go tool` builds the pinned versions on first use.

## Day to day

```sh
just verify               # every check CI runs before building binaries
just fix                  # format and autofix
just build                # out/heinzel for this machine
GOARCH=arm64 just build   # out/heinzel for the VM
just version              # the version this commit would release as
just version dev.42       # a pre-release of it
```

`just build` also reads `VERSION` (baked in, printed by `heinzel version`;
`dev` by default), `GOOS` (`linux` by default) and `OUT` (`out/heinzel`).

## Test coverage

`just verify` fails when Go statement coverage drops below 85%, the same way
locally and in CI. `scripts/coverage.sh` checks it with Go's own
`go tool cover`, on a profile from `go test -coverpkg=./...`, so a test counts
toward every package it exercises. There's no coverage service.

Left out of the total:

| Excluded | Why |
|---|---|
| `cmd/` | Startup wiring: `main` only sets up logging and calls `internal/cli`, which is tested. |
| Test files | Not part of the service. |

Code that's hard to reach is not a reason to exclude it. When a change drops
coverage below the floor, add tests for what the change does. The floor is
`floor` at the top of `scripts/coverage.sh`, and the exclusions are `exclude`
there, with a comment saying why for each.

`just verify` writes its reports to `out/reports/`: `go-junit.xml`, and
`go-coverage.out` (`go tool cover -html=out/reports/go-coverage.out`).

## Builds and releases

Heinzel ships as a static binary for systemd, not a container image
(ADR-0002). Each PR and each push to `main` will build linux/amd64 and
linux/arm64 binaries, versioned as the release they'd become
(`0.3.0-pr.17.3`, `0.3.0-dev.42`), and keep them as workflow artifacts.
Release, run by hand, will tag `vX.Y.Z` and publish a GitHub Release with
the binaries `main`'s CI tested, rebuilding nothing. Only releases touch git.

The CI workflow comes with #3 and the release workflow with #4. Deploying to
the VM comes later, with the VM deployment ticket.

## Repository setup

Once, in the GitHub repo's settings:

- **General → Pull Requests**: allow squash merging only, with the default
  message set to *Pull request title*.
- **Rules → Rulesets** for `main`, once CI exists: require a pull request and
  the status checks `verify` and `PR title is a conventional commit`.
- **Which machine runs the jobs**: the Actions variable `CI_RUNNER` names a
  runner label, as in Wanderleaf; unset, jobs run on GitHub's `ubuntu-latest`.
