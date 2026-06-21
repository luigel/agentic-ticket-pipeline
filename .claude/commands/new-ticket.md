Create a new ticket from this request: $ARGUMENTS

Steps:

1. Look in `.agent/tickets/backlog/`, `.agent/tickets/in-progress/`, and `.agent/tickets/done/` to find the highest existing ticket number across all three. New ticket number = highest + 1, zero-padded to 3 digits (e.g. 001, 002, 042).

2. Derive a short kebab-case slug from the request (max 5 words, lowercase, hyphens). Example: "fix the auth bug where tokens expire early" → `fix-auth-token-expiry`.

3. Create the ticket folder at `.agent/tickets/backlog/TICKET-{number}-{slug}/` containing:

**ticket.md**:
```markdown
# TICKET-{number}: {short title}

**Created:** {today's date, ISO format}
**Type:** {infer: bug | feature | chore | refactor — ask me if genuinely ambiguous}

## Request

{the raw request, lightly cleaned up but not reinterpreted}

## Context

{any relevant context you can infer from the request or current repo state — e.g. files mentioned, related existing code. Leave blank if none.}
```

**status.json**:
```json
{
  "ticket_id": "TICKET-{number}",
  "stage": "backlog",
  "created_at": "{ISO timestamp}",
  "updated_at": "{ISO timestamp}",
  "history": [
    {"stage": "backlog", "at": "{ISO timestamp}"}
  ]
}
```

4. Append one line to `.agent/log.jsonl`:
```json
{"event": "ticket_created", "ticket_id": "TICKET-{number}", "at": "{ISO timestamp}"}
```

5. Confirm to me with just: the ticket ID, title, and folder path. Don't start triaging or working on it — creation only.

If the request is too vague to even draft a one-paragraph description (not the same as "needs more technical detail" — that's fine, the spec stage handles that), ask me one clarifying question instead of guessing.
