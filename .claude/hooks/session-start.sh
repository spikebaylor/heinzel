#!/usr/bin/env bash
# SessionStart: in a Claude Code cloud session, make the tools `just verify`
# needs available. Cloud containers may not have just. Anywhere else this does
# nothing. Heinzel's tests need no Docker: its store is SQLite.
set -u

[ "${CLAUDE_CODE_REMOTE:-}" = "true" ] || exit 0

if ! command -v just >/dev/null 2>&1; then
  pip install --quiet rust-just >/dev/null 2>&1 || echo "session-start: could not install just" >&2
fi
exit 0
