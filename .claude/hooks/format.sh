#!/usr/bin/env bash
# PostToolUse on Edit/Write: format the Go file just written, so formatting
# never costs a verify round trip. Errors are ignored: `just verify` is the gate.
set -u

command -v jq >/dev/null 2>&1 || exit 0
file=$(jq -r '.tool_input.file_path // empty' 2>/dev/null)
cd "$CLAUDE_PROJECT_DIR" || exit 0

case "$file" in
  *.go) gofmt -w "$file" ;;
esac >/dev/null 2>&1
exit 0
