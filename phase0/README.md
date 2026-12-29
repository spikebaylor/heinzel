# Phase 0: hand test of the launch path (#1)

Everything here is done by hand, before any Heinzel code: fire one Wanderleaf
ticket into a cloud session through a routine's API trigger, and check that
the session leaves a PR and a result comment Heinzel could read. The formats
the test settles are in [`docs/contracts.md`](../docs/contracts.md).

The ticket for the test is **Wanderleaf #259** (a Feature). It deliberately
has no `ready-for-agent` label; the job card is the go-ahead.

| File | What it is |
| ---- | ---------- |
| `routine-prompt.md` | The saved prompt for the implement routine. |
| `fire.sh` | Builds a job card and POSTs it to the routine. Run on the VM. |
| `check.sh` | Checks the finished job against the contract, as Heinzel will. |
| `receiver.py` | Logs Stop hook callbacks on the VM, for the side test. |
| Wanderleaf `.claude/jobs/implement.md` | What the session does. In Wanderleaf PR #260, not here. |
| Wanderleaf `.claude/hooks/heinzel-stop.sh` | The Stop hook for the side test, in the same PR. |

The token never goes in this repo, a chat or a command line: it lives in a
`chmod 600` file on the VM, and `fire.sh` reads it from there.

## Before the run

1. **Merge Wanderleaf PR #260**, which adds `.claude/jobs/implement.md` and the
   Stop hook. A routine clones the default branch, so the job file has to be on
   `main` before the fire. The hook does nothing in an ordinary session.
2. **Create the routine** at [claude.ai/code/routines](https://claude.ai/code/routines):
   - Name: `Heinzel · Wanderleaf · implement`.
   - Prompt: the block in `routine-prompt.md`.
   - Repository: `spikebaylor/Wanderleaf` only.
   - Model: the one the old Wanderleaf Auto Agent used.
   - Environment: the one the old Wanderleaf Auto Agent used, so `just verify`
     works the same.
   - Connectors: remove all of them (Advanced settings > Connectors).
   - Trigger: **API** only, no schedule. Copy the **Fire URL**, then **Generate
     token** and copy the token straight into the file in step 3. It's shown
     once.
3. **Store the fire URL and token on the VM**:

   ```bash
   mkdir -p ~/.config/heinzel
   install -m 600 /dev/null ~/.config/heinzel/phase0.env
   $EDITOR ~/.config/heinzel/phase0.env
   ```

   ```bash
   ROUTINE_FIRE_URL=https://api.anthropic.com/v1/claude_code/routines/trig_.../fire
   ROUTINE_TOKEN=sk-ant-oat01-...
   # Only for the Stop hook side test (below); leave out otherwise.
   CALLBACK_URL=https://<vm>.<tailnet>.ts.net/callback
   ```

   The VM needs `jq`, `curl` and `openssl`, and `gh` logged in for `check.sh`.
4. **Dry run**: `phase0/fire.sh --dry-run 259` prints the job card it would
   send and sends nothing.

## Fire

```bash
phase0/fire.sh 259
```

It prints the job ID and the session link, and keeps the card and the fire
response under `~/.local/state/heinzel/phase0/<job_id>/`. Open the link to
watch, but don't type into the session: the point is to see it work alone.

A `429` means the hourly fire limit (30 per routine, 100 per account); a `400`
usually means the routine is paused.

## After the run

```bash
phase0/check.sh <job_id>
```

It finds the result comment the way Heinzel will (marker, author, matching
job ID), parses the JSON block and checks it. Then look yourself:

- [ ] The session started from the card (its first steps read the payload and
      `.claude/jobs/implement.md`).
- [ ] The branch is `feature/259-<slug>`, from `main`, not a `claude/` branch.
- [ ] The PR targets `main`, its title is `feat(259): ...` and its body starts
      with `Closes #259` and names the job ID.
- [ ] The issue has `agent:pr-open` (or `needs-triage` if it gave up), its
      status is In progress, and it has exactly one result comment.
- [ ] `check.sh` says all checks passed.
- [ ] The session didn't merge the PR.
- [ ] Note how long it took, whether CI went green, and whether it stopped on
      a permission prompt at any point.

If the PR is good, review and merge it as you would any Wanderleaf PR. Then
tick the first acceptance criterion on #1, and note anything the session did
that the contract didn't expect, so `docs/contracts.md` can be corrected
before phase 1 codes against it.

## Side tests

### Stop hook through Tailscale Funnel

Does a committed Stop hook fire in an Anthropic-hosted session, and can it
reach the VM?

1. On the VM, run `python3 phase0/receiver.py` (it listens on
   `127.0.0.1:8787`), then `tailscale funnel --bg 8787`, and note the
   `https://<vm>.<tailnet>.ts.net` address it shows.
2. Put that address with `/callback` on the end as `CALLBACK_URL` in
   `phase0.env`.
3. Add the bare host (`<vm>.<tailnet>.ts.net`) to the routine's cloud
   environment under **Network access > Allowed domains**, keeping **Allow
   package managers** ticked. Without it the environment's proxy blocks the
   call.
4. Fire as above. Callbacks land in `~/.local/state/heinzel/phase0/callbacks.jsonl`,
   with `token_ok` saying whether the token matched the card.

Write down whether it fired, how many times (Stop runs at the end of every
turn, not only the last), and whether `remote_session_id` matches the session
ID from the fire response. Run 1 and this side test can be the same fire.

### `claude --cloud` with nobody watching

From a Wanderleaf checkout on the VM, with the Claude Code CLI logged in to
your claude.ai account:

```bash
claude --cloud "List the open Wanderleaf issues labelled needs-triage with gh api (REST only) and report how many there are. Change nothing."
```

Write down whether the command returns at once or waits, whether the session
runs to the end without anyone answering it, and whether it shows up next to
the routine's runs.

### Pro concurrency

How many sessions run at once before the limit notice appears? Use a
throwaway routine (`Heinzel · probe`, any repo, no connectors, API trigger)
whose prompt is `Run sleep 900 in the shell, then reply done. Change nothing.`
Fire it once a minute from the routine's **Run now** button and count how
many are running when a run shows "You were at the limit for tasks Claude can
work on at the same time." Delete the probe routine afterwards.

## Findings to write up on #1

```markdown
## Phase 0 findings

- **Run:** job `<job_id>`, session `<id>`, PR #<n>. Took <minutes>. CI <green/red>. check.sh: <passed/failed: ...>.
- **Surprises vs. the contract:** ...
- **Stop hook:** fired <yes/no>, <n> times; remote_session_id <matches/doesn't match> the fire response.
- **claude --cloud:** returns <at once/waits>; ran unattended <yes/no>; ...
- **Pro concurrency:** limit notice at <n> sessions.
```
