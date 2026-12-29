---
status: accepted
---

# Heinzel ships as a versioned binary run by systemd, built once and promoted

Heinzel runs on one VM as a `heinzel` systemd service, under its own system
user, with its config at `/etc/heinzel/heinzel.yaml`, its SQLite database at
`/var/lib/heinzel/heinzel.db` and its secrets through systemd credentials. So
it ships as a static Go binary, not a container image.

Every PR and every push to `main` builds the binary for linux/amd64 and
linux/arm64, versioned as the release it would become (`0.3.0-pr.17.3`,
`0.3.0-dev.42`), and keeps those builds as workflow artifacts. Release finds the
binaries `main`'s CI built and tested for the head commit, tags git `vX.Y.Z` and
attaches them to a GitHub Release. Nothing is rebuilt.

## Why

- **It's a single process on a single machine.** Heinzel needs a file system,
  systemd's restart and resource limits, and credentials; a container adds a
  runtime and a registry and gives it nothing it needs. With no cgo, one machine
  cross-builds every target.
- **What ships is what was tested.** As in Wanderleaf (its ADR-0002), a rebuild
  at release time would be bytes nobody tested. Release promotes the build CI
  already made.
- **One version calculator.** `scripts/version.sh` (svu over conventional
  commits) computes every version, pre-release or release, so they can't
  disagree. PR titles are linted because squash merges make them the commit
  subjects.
- **Pre-releases stay out of git.** Only releases are tagged; pre-release builds
  live as artifacts and expire with them.

## Consequences

- `just build` takes `GOOS`, `GOARCH`, `VERSION` and `OUT`, so CI and a person
  build the same way; `heinzel version` prints the version baked in.
- There is no image, so Wanderleaf's image cleanup workflow has no counterpart
  here: workflow artifacts expire by themselves.
- Deploying is a later step: the VM deployment ticket adds the systemd unit and
  a release step that installs the binary and restarts the service.
