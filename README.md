# Agentic Ticket Pipeline

A local, file-based agentic workflow for Claude Code. Tickets live as markdown
in your own repo — no Jira, no GitHub Issues. Each ticket moves through a
pipeline of subagents, with two human approval gates: **spec approval** and
**PR approval**.

## Pipeline

```
backlog → triaging → spec_writing → awaiting_spec_approval 🔴
   → planning → implementing → self_reviewing → testing
   → pr_ready → awaiting_pr_approval 🔴 → merged (archived to done/)
```

Automatic loops (no human involved):
- `self_reviewing` → finds blockers → back to `implementing`
- `testing` → tests fail → back to `implementing`

Human loops (you decide):
- `awaiting_spec_approval` → reject → back to `spec_writing` (with your feedback)
- `awaiting_pr_approval` → reject → back to `implementing` (with your feedback)

## Setup

1. Copy `.claude/` and `.agent/` into the root of your repo.
2. Make scripts executable: `chmod +x .agent/*.sh`
3. Confirm dependencies are installed: `jq`, `gh` (GitHub CLI, authenticated), `claude` (Claude Code CLI).
4. Add `.agent/tickets/*/.gitkeep` is already there so empty folders survive git — remove once real tickets exist if you prefer.

## Configuration

`.agent/config.yaml` controls pipeline-wide behavior:

```yaml
require_spec_approval: true   # set to false to skip the spec gate
```

When `false`, `run.sh` advances a ticket from `awaiting_spec_approval`
straight into `planning` automatically — no human review of the spec. Useful
once you trust the pipeline on a given codebase, or for low-risk tickets you
don't want to babysit. Flip it back to `true` any time; it only affects
tickets reaching that gate while it's off.

The PR-approval gate (`awaiting_pr_approval`) is **not** configurable — it
always requires `.agent/approve.sh`. That's intentional: skipping spec review
means trusting the plan/implementation loop to self-correct; skipping PR
review would mean no human ever looks at the diff before merge, which this
pipeline doesn't offer as an option.

`config.yaml` is never overwritten by re-running `install.sh` — same
protection as your ticket history.

## Day-to-day usage

**Create a ticket:**
```bash
claude /new-ticket "fix the auth bug where tokens expire 5 min early on refresh"
```
Lands in `.agent/tickets/backlog/TICKET-XXX-.../`.

**Run the pipeline** (manually, or stick this in a cron job):
```bash
.agent/run.sh                # process every in-progress ticket once
.agent/run.sh TICKET-003     # process just one
```

**Approve or reject at a gate:**
```bash
.agent/approve.sh TICKET-003                              # approve, advance
.agent/approve.sh TICKET-003 --reject "needs to handle X"  # send back with feedback
.agent/approve.sh TICKET-003 --reject                      # opens $EDITOR for feedback
```

## Folder structure

```
.agent/
├── tickets/
│   ├── backlog/        # not yet triaged, or needs_info
│   ├── in-progress/    # actively moving through the pipeline
│   │   └── TICKET-003-fix-auth-bug/
│   │       ├── ticket.md          # original request (from /new-ticket)
│   │       ├── spec.md            # from spec-writer
│   │       ├── spec-feedback.md   # only if you rejected a spec — accumulates rounds
│   │       ├── plan.md             # from planner
│   │       ├── review.md          # from self-reviewer
│   │       ├── qa-report.md       # from qa-tester
│   │       ├── pr-feedback.md     # only if you rejected a PR
│   │       ├── blocker.md         # only if implementer hit a blocker
│   │       └── status.json        # the state machine
│   └── done/            # merged or merged-as-duplicate tickets, full trail intact
├── config.yaml           # pipeline settings (e.g. require_spec_approval)
├── run.sh                # controller — call this to advance the pipeline
├── approve.sh            # your gate — approve or reject with feedback
└── log.jsonl             # append-only event log across all tickets

.claude/
├── commands/
│   └── new-ticket.md     # /new-ticket slash command
└── agents/
    ├── triage.md          # classify, dedupe/merge, route
    ├── spec-writer.md     # writes spec.md, grounded in real code
    ├── planner.md         # turns approved spec into ordered steps
    ├── implementer.md     # writes code, commits per step
    ├── self-reviewer.md   # adversarial diff review before QA
    ├── qa-tester.md       # writes/runs tests
    └── pr-creator.md      # opens the PR, then stops
```

## Design notes worth knowing

- **`status.json.history`** is an append-only log per ticket — every stage
  transition, with a timestamp and a reason. `git log` on a ticket's folder
  gives you a free audit trail.
- **Triage can merge duplicates.** If two tickets describe the same root
  problem, triage archives the duplicate into `done/` with `"stage": "merged"`
  and a note on the surviving ticket — it does not silently delete anything.
- **Feedback accumulates, never overwrites.** Multiple rejection rounds on the
  same gate all append to the same feedback file with timestamps.
- **Implementer can bounce a ticket backward** if the plan turns out to be
  wrong once it hits real code — this is intentional, not a bug. It writes
  `blocker.md` and sends the ticket back to `planning` rather than improvising.
- **No agent merges its own PR or approves its own gate.** Both human gates
  are enforced by `run.sh` simply refusing to call the next agent until
  `approve.sh` flips the stage — there's no agent-side way around this.

## Extending

To add a new stage (e.g. a security-review agent before PR), you'd:
1. Add a new stage name and case to `.agent/run.sh`.
2. Write the new `.claude/agents/your-agent.md`.
3. Update the upstream agent's "advance to" stage and the downstream agent's
   expectations to slot it in.
