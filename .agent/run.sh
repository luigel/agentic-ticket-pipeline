#!/bin/bash
# .agent/run.sh
#
# Controller for the agentic ticket pipeline. Run manually or via cron.
# For each ticket in .agent/tickets/in-progress/, looks at its current stage
# and invokes the matching Claude Code subagent. Stops at human-approval gates.
#
# Usage:
#   .agent/run.sh              # process all in-progress tickets once
#   .agent/run.sh TICKET-003   # process just one ticket
#
# Requires: claude CLI (Claude Code), jq

set -uo pipefail  # not -e: one ticket failing shouldn't kill the whole run

ONLY_TICKET="${1:-}"

CONFIG_FILE=".agent/config.yaml"
REQUIRE_SPEC_APPROVAL="true"
if [ -f "$CONFIG_FILE" ]; then
  # Minimal YAML read: grab the value for require_spec_approval, default true if absent/malformed
  parsed=$(grep -E '^\s*require_spec_approval\s*:' "$CONFIG_FILE" | head -n1 | sed -E 's/^[^:]+:\s*//; s/\s*#.*$//; s/[[:space:]]+$//')
  if [ "$parsed" = "false" ]; then
    REQUIRE_SPEC_APPROVAL="false"
  fi
fi

echo "=== Agent pipeline run: $(date -u +"%Y-%m-%dT%H:%M:%SZ") ==="
if [ "$REQUIRE_SPEC_APPROVAL" = "false" ]; then
  echo "ℹ️  require_spec_approval is OFF — specs will advance to planning automatically"
fi

for ticket_dir in .agent/tickets/in-progress/*/; do
  [ -d "$ticket_dir" ] || continue
  ticket_dir="${ticket_dir%/}"

  ticket_id=$(jq -r '.ticket_id' "$ticket_dir/status.json" 2>/dev/null)
  if [ -z "$ticket_id" ] || [ "$ticket_id" = "null" ]; then
    echo "⚠️  Skipping $ticket_dir — unreadable status.json"
    continue
  fi

  if [ -n "$ONLY_TICKET" ] && [ "$ticket_id" != "$ONLY_TICKET" ]; then
    continue
  fi

  stage=$(jq -r '.stage' "$ticket_dir/status.json")
  echo ""
  echo "--- $ticket_id [$stage] ---"

  case "$stage" in
    backlog|triaging)
      claude -p "Triage the ticket at $ticket_dir" --agent triage
      ;;
    spec_writing)
      claude -p "Write or revise the spec for the ticket at $ticket_dir" --agent spec-writer
      ;;
    awaiting_spec_approval)
      if [ "$REQUIRE_SPEC_APPROVAL" = "false" ]; then
        echo "⏩ Skipping spec approval (require_spec_approval: false) — advancing to planning"
        now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
        jq --arg now "$now" \
          '.stage = "planning" | .updated_at = $now | .history += [{"stage": "planning", "at": $now, "note": "auto-advanced: require_spec_approval is false"}]' \
          "$ticket_dir/status.json" > "$ticket_dir/status.json.tmp" && mv "$ticket_dir/status.json.tmp" "$ticket_dir/status.json"
        echo "{\"event\": \"spec_approval_auto_skipped\", \"ticket_id\": \"$ticket_id\", \"at\": \"$now\"}" >> .agent/log.jsonl
        claude -p "Write the implementation plan for the ticket at $ticket_dir" --agent planner
      else
        echo "⏸  Waiting on you — review: $ticket_dir/spec.md"
        echo "    Run: .agent/approve.sh $ticket_id"
      fi
      ;;
    planning)
      claude -p "Write the implementation plan for the ticket at $ticket_dir" --agent planner
      ;;
    implementing)
      claude -p "Implement the plan for the ticket at $ticket_dir" --agent implementer
      ;;
    self_reviewing)
      claude -p "Self-review the implementation for the ticket at $ticket_dir" --agent self-reviewer
      ;;
    testing)
      claude -p "Run QA on the ticket at $ticket_dir" --agent qa-tester
      ;;
    pr_ready)
      claude -p "Create the PR for the ticket at $ticket_dir" --agent pr-creator
      ;;
    awaiting_pr_approval)
      pr_url=$(jq -r '.pr_url // "unknown"' "$ticket_dir/status.json")
      echo "⏸  Waiting on you — review PR: $pr_url"
      echo "    Run: .agent/approve.sh $ticket_id"
      ;;
    needs_info)
      echo "⏸  Needs info from you — see: $ticket_dir/ticket.md (Triage Question section)"
      ;;
    *)
      echo "⚠️  Unknown stage '$stage' — skipping"
      ;;
  esac
done

echo ""
echo "=== Run complete ==="
