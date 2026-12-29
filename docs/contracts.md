# Contracts between Heinzel and its sessions

Heinzel talks to a cloud session in two places only: the **job card** it sends
when it fires a routine, and the **result comment** the session leaves on
GitHub when it is done. Phase 1 codes against this page. Version 1 is the
format used in the phase 0 hand test (#1); change it here first, and bump the
version when a field changes meaning.

## Job card

Heinzel fires a routine with `POST /v1/claude_code/routines/{trigger_id}/fire`.
The body's `text` field is the job card, as a single JSON object and nothing
else. The routine receives `text` inside a `<routine-fire-payload>` block that
marks it as untrusted; the routine's saved prompt is what tells the session to
act on it. The job's instructions live in that saved prompt, one routine per
repo and job kind (see [`phase0/routine-prompt.md`](../phase0/routine-prompt.md)),
so the target repo carries nothing for Heinzel.

```json
{
  "heinzel_job": 1,
  "job_id": "wl-259-implement-r1-20261229T1500Z",
  "kind": "implement",
  "repo": "spikebaylor/Wanderleaf",
  "issue": 259,
  "pr": null,
  "issue_type": "Feature",
  "base_branch": "main",
  "round": 1,
  "deadline": "2026-12-29T18:00:00Z"
}
```

| Field | Type | Meaning |
| ----- | ---- | ------- |
| `heinzel_job` | integer | Contract version. `1` for now. A session that doesn't know the version gives up. |
| `job_id` | string | Unique per fire, made by Heinzel. `[A-Za-z0-9._-]`, at most 80 characters. The fire endpoint has no idempotency key, so this is how a duplicate fire is spotted. |
| `kind` | string | The job to do. Each kind is its own routine with its own prompt, and the session checks the card's kind matches. Phase 0 has `implement` only; `review` comes later. |
| `repo` | string | `owner/name`. Must match the repository the routine cloned; the session gives up otherwise. |
| `issue` | integer | The issue the job is about. |
| `pr` | integer or null | The pull request, for kinds that work on one (`review`, later implement rounds). `null` for a first implement round. |
| `issue_type` | string | GitHub issue type: `Feature`, `Bug` or `Task`. Picks the branch prefix. |
| `base_branch` | string | Branch to start from and open the PR against. `main` for Wanderleaf. |
| `round` | integer | 1 for the first attempt. Later rounds answer review findings on `pr` (not in phase 0). |
| `deadline` | string | RFC 3339 UTC. A session that starts after it reports `expired` without working; one still working at it stops and reports `gave_up`. |
There is no callback. In an Anthropic-hosted session, Claude Code runs hooks
only from the repository's own `.claude/settings.json` and an organization's
server-managed settings, not from user settings
([cloud environments docs](https://code.claude.com/docs/en/cloud-environments#setup-scripts-vs-sessionstart-hooks)),
so a Stop hook would mean committing Heinzel files to every repo it works on.
Heinzel learns a job is done by polling for the result comment and label.

## Result comment

When a job ends, however it ends, the session posts exactly one comment on the
**issue** (`repos/{repo}/issues/{issue}/comments`), shaped like this:

````markdown
<!-- heinzel:result job_id=wl-259-implement-r1-20261229T1500Z -->
**Heinzel** · implement · `pr_open`

Each screen now sets the tab title through a small useTabTitle hook.

```json
{
  "heinzel_result": 1,
  "job_id": "wl-259-implement-r1-20261229T1500Z",
  "kind": "implement",
  "outcome": "pr_open",
  "issue": 259,
  "pr": 312,
  "branch": "feature/259-tab-titles",
  "ci": "passed",
  "session_id": "cse_…",
  "summary": "Each screen now sets the tab title through a small useTabTitle hook.",
  "findings": [
    {"kind": "note", "text": "Shared view keeps the server-set title, as the ticket says."}
  ]
}
```
````

The first line is the marker; the first fenced `json` block is the payload. The
line in between is for people and is not parsed.

| Field | Type | Meaning |
| ----- | ---- | ------- |
| `heinzel_result` | integer | Contract version, `1`. |
| `job_id` | string | Copied from the job card. Must match the marker. |
| `kind` | string | Copied from the job card. |
| `outcome` | string | `pr_open`: a PR is open and closes the issue. `gave_up`: the session stopped without a PR it stands behind. `expired`: the deadline had passed before work started. |
| `issue` | integer | Copied from the job card. |
| `pr` | integer or null | The PR opened or worked on, or `null`. |
| `branch` | string or null | The head branch, or `null`. |
| `ci` | string | State of the PR's checks when the session stopped: `passed`, `failed`, `pending` or `none` (no PR). |
| `session_id` | string or null | `$CLAUDE_CODE_REMOTE_SESSION_ID` if the session has it. Lets Heinzel match a result to the fire response. |
| `summary` | string | One line, at most 200 characters, what happened. |
| `findings` | array | Things a person or a later job should know. Each item: `kind` (`blocker`, `question` or `note`), `text`, and optionally `file` and `line`. Empty array when there's nothing. |

### Labels set with the result

The session sets the label in the same breath as the comment, so a poller can
use either:

| Outcome | Label added to the issue |
| ------- | ------------------------ |
| `pr_open` | `agent:pr-open` |
| `gave_up`, `expired` | `needs-triage` |

Labels are added with `POST /issues/{n}/labels`, which creates a missing label,
never by replacing the whole set.

### How Heinzel reads it

1. List the issue's comments since the fire time.
2. Keep comments whose body starts with `<!-- heinzel:result job_id=` **and**
   whose author is the GitHub account the routines run as. Anyone who can
   comment can write the marker, so the author check is not optional.
3. Take the `job_id` from the marker, ignore it unless it's a job Heinzel
   issued, then parse the first ```` ```json ```` fence and check that its
   `job_id` matches.
4. More than one result for a job: the first one wins, and the rest are logged
   as duplicates.
5. No result by the deadline plus a grace period: the job is lost. Heinzel
   checks for a PR from the expected branch before it fires again.

`phase0/check.sh` does steps 1 to 3 by hand and is the reference for the
phase 1 parser.

## Branch names

The job file branches from `base_branch` as `<prefix>/<issue>-<slug>`, where
the slug is the issue title in lower case, words joined by `-`, cut at a word boundary to at most 40
characters:

| `issue_type` | Prefix |
| ------------ | ------ |
| `Feature` | `feature` |
| `Bug` | `bug` |
| `Task` | `task` |

This overrides the `claude/` prefix cloud sessions use by default, which the
docs allow when the prompt names the branch.
