# The repo's contract: every check and build an agent, a person or CI runs goes
# through these recipes, so all three get the same answer. CI's YAML only calls
# them. Run `just` to list them.

set shell := ["bash", "-euo", "pipefail", "-c"]

go_tool := "go tool -modfile=tools/go.mod"
# actionlint has a module of its own: it needs an older go.yaml.in/yaml/v4 than
# golangci-lint's gosec, so the two can't share tools/go.mod. -shellcheck= turns
# off its shellcheck pass, which runs only where shellcheck happens to be
# installed (CI's runner, not most laptops), so the step gives one answer.
actionlint := "go tool -modfile=tools/actionlint/go.mod actionlint -shellcheck="
step := "scripts/step.sh"

# List the recipes
default:
    @just --list --unsorted

# Everything CI checks before building binaries. Run it before calling work done.
verify:
    @mkdir -p out/reports
    @{{step}} "Go lint" {{go_tool}} golangci-lint run ./...
    @{{step}} "Workflow lint" just _lint-workflows
    @{{step}} "Go tests" {{go_tool}} gotestsum --junitfile out/reports/go-junit.xml -- -coverpkg=./... -coverprofile=out/reports/go-coverage.out ./...
    @{{step}} "Go coverage" scripts/coverage.sh out/reports/go-coverage.out
    @echo "✓ verify passed"

# Format everything and apply automatic lint fixes
fix:
    {{go_tool}} golangci-lint fmt ./...
    {{go_tool}} golangci-lint run --fix ./... || true
    @echo "fixed what could be fixed; run just verify for what's left"

# GOOS and GOARCH pick the target: linux and this machine's architecture by
# default (the VM is linux/arm64). VERSION is baked in and is what `heinzel
# version` prints: dev by default; CI sets it from `just version`. OUT is where
# the binary goes. No cgo, so one machine builds for every target.
# Build the heinzel binary to out/heinzel
build:
    #!/usr/bin/env bash
    set -euo pipefail
    export CGO_ENABLED=0 GOOS="${GOOS:-linux}" GOARCH="${GOARCH:-$(go env GOARCH)}"
    out="${OUT:-out/heinzel}" version="${VERSION:-dev}"
    mkdir -p "$(dirname "$out")"
    go build -trimpath -ldflags "-s -w -X main.version=$version" -o "$out" ./cmd/heinzel
    echo "built $out for $GOOS/$GOARCH, version $version"

# The version this commit would release as; with an id, a pre-release of it
version prerelease="":
    @scripts/version.sh {{prerelease}}

# actionlint over .github/workflows, once there are any (CI arrives with #3)
_lint-workflows:
    @if compgen -G ".github/workflows/*.y*ml" >/dev/null; then {{actionlint}}; else echo "no workflows to lint yet"; fi
