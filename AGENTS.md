# AGENTS.md

Heinzel, a small Go service that picks GitHub issues ready for an agent, fires
Claude Code sessions to work them, and follows each job to its pull request.
It runs on one VM under systemd. The design is the Heinzel design doc; the work
is planned as issues in this repo, grouped into phase milestones.
`README.md` covers how it's built and ships; this file is how to work in it.
The decisions behind its shape are in `docs/adr/`: read the relevant one
before changing CI, versioning or how Heinzel ships. Accepted ADRs are history:
when work changes a decision one records, write a new ADR that supersedes it
(and mark the old one `superseded`) rather than rewriting the old one.

## Done means `just verify` passes

`just verify` runs every check CI runs before building binaries, with one line
per step and the tail of the log on failure. Run it before calling any change
done, and fix what it reports rather than working around it. It needs only Go
and just: the tests need no Docker, since Heinzel's store is SQLite.

`just` lists the other recipes. `just fix` formats and applies lint autofixes,
so formatting is never worth hand-editing. `just build` builds `out/heinzel`
(set `GOARCH=arm64` for the VM).

## Layout

- `cmd/heinzel`: `main` only sets up logging and hands the arguments to
  `internal/cli`, which runs the command they name.
- `internal/config`, `internal/store`, `internal/github`, `internal/launcher`,
  `internal/jobs`: settings, the SQLite job store, the GitHub App client,
  launching sessions, and the job lifecycle. Each says in its package comment
  what it holds and which ticket fills it in.

## Conventions the tests hold you to

- **Coverage**: `just verify` fails below 85% of Go statements
  (`scripts/coverage.sh`). Meet it with tests that check what your change
  does. Don't add an exclusion or lower the floor to get green; README.md's
  "Test coverage" says what belongs in the exclusions.
- **Logging**: `log/slog` only, through the default logger, which `main` sets
  to JSON on stdout (journald keeps it). Never log a token, a key or a request
  body. golangci-lint's `forbidigo` rejects the `log` package.
- **Workflows**: `just verify` lints `.github/workflows` with actionlint
  (pinned in `tools/actionlint`); a workflow change is proven by the CI run
  it triggers, so say in the PR which run that is.
- **Secrets**: never in the repo or the config file. They reach Heinzel through
  systemd credentials (ADR-0002).

## Commits and versions

PRs are squash-merged, so the PR title becomes the commit and decides the next
version: `feat:` minor, `fix:` patch, `feat!:` or `BREAKING CHANGE:` major;
`docs:`, `chore:`, `test:`, `refactor:`, `ci:` release nothing. Put an issue
number in the scope when there is one: `feat(12): poll for ready issues`.

Branch from `main`, with the prefix set by the issue's type: `feature/<n>-<slug>`,
`bug/<n>-<slug>` or `task/<n>-<slug>`. The PR body closes the issue.
