#!/usr/bin/env python3
"""Phase 0 (#1): log the Stop hook's callbacks on the VM.

    python3 phase0/receiver.py            # listens on 127.0.0.1:8787

Put it behind Tailscale Funnel (`tailscale funnel --bg 8787`) so a cloud
session can reach it. Each POST to /callback is appended as one JSON line to
$HEINZEL_STATE/callbacks.jsonl, with "token_ok" saying whether its
callback_token matches a job card that phase0/fire.sh wrote. The token itself
is not logged. Standard library only.
"""

import hmac
import json
import os
import pathlib
import sys
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STATE = pathlib.Path(
    os.environ.get("HEINZEL_STATE", "~/.local/state/heinzel/phase0")
).expanduser()
PORT = int(os.environ.get("HEINZEL_PORT", "8787"))
MAX_BODY = 64 * 1024


def token_ok(job_id, token):
    if not isinstance(job_id, str) or not isinstance(token, str):
        return False
    if "/" in job_id or job_id.startswith("."):
        return False
    card = STATE / job_id / "card.json"
    try:
        expected = json.loads(card.read_text()).get("callback_token", "")
    except (OSError, ValueError):
        return False
    return bool(expected) and hmac.compare_digest(expected, token)


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.path != "/callback":
            self.send_error(404)
            return
        length = int(self.headers.get("Content-Length") or 0)
        if length <= 0 or length > MAX_BODY:
            self.send_error(413 if length > MAX_BODY else 400)
            return
        try:
            data = json.loads(self.rfile.read(length))
            if not isinstance(data, dict):
                raise ValueError
        except ValueError:
            self.send_error(400)
            return
        token = data.pop("callback_token", None)
        entry = {
            "received_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "token_ok": token_ok(data.get("job_id"), token),
            "body": data,
        }
        STATE.mkdir(parents=True, exist_ok=True)
        with open(STATE / "callbacks.jsonl", "a") as log:
            log.write(json.dumps(entry) + "\n")
        print(json.dumps(entry), flush=True)
        self.send_response(204)
        self.end_headers()

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    print(f"listening on 127.0.0.1:{PORT}, logging to {STATE / 'callbacks.jsonl'}",
          file=sys.stderr)
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
