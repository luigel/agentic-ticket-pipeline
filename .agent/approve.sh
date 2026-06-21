#!/bin/bash
# .agent/approve.sh
#
# Usage:
#   .agent/approve.sh TICKET-003                          # approve, advance to next stage
#   .agent/approve.sh TICKET-003 --reject "feedback here"  # send back with feedback
#   .agent/approve.sh TICKET-003 --reject                  # opens $EDITOR for feedback
#
# Works for both gates: awaiting_spec_approval and awaiting_pr_approval.
# Which gate it is determines where it advances to / sends back to.

set -euo pipefail

TICKET_ID="${1:-}"
ACTION="${2:-}"
FEEDBACK="${3:-}"

if [ -z "$TICKET_ID" ]; then
  echo "Usage: .agent/approve.sh TICKET-XXX [--reject \"feedback\"]"
  exit 1
fi

TICKET_DIR=$(find .agent/tickets/in-progress -maxdepth 1 -type d -iname "${TICKET_ID}-*" | head -n1)

if [ -z "$TICKET_DIR" ]; then
  echo "No in-progress ticket found matching ${TICKET_ID}"
  exit 1
fi

STATUS_FILE="${TICKET_DIR}/status.json"
CURRENT_STAGE=$(jq -r '.stage' "$STATUS_FILE")
NOW=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

case "$CURRENT_STAGE" in
  "awaiting_spec_approval")
    APPROVE_NEXT="planning"
    REJECT_NEXT="spec_writing"
    FEEDBACK_FILE="${TICKET_DIR}/spec-feedback.md"
    ;;
  "awaiting_pr_approval")
    APPROVE_NEXT="merged"
    REJECT_NEXT="implementing"
    FEEDBACK_FILE="${TICKET_DIR}/pr-feedback.md"
    ;;
  *)
    echo "⚠️  ${TICKET_ID} is at stage '${CURRENT_STAGE}', not an approval gate. Nothing to do."
    exit 1
    ;;
esac

if [ "$ACTION" = "--reject" ]; then
  if [ -z "$FEEDBACK" ]; then
    FEEDBACK_TMP=$(mktemp)
    echo "# Feedback for ${TICKET_ID} (rejecting stage: ${CURRENT_STAGE})" > "$FEEDBACK_TMP"
    echo "# Lines starting with # are ignored. Save and close to submit." >> "$FEEDBACK_TMP"
    "${EDITOR:-nano}" "$FEEDBACK_TMP"
    FEEDBACK=$(grep -v '^#' "$FEEDBACK_TMP" | sed '/^\s*$/d')
    rm "$FEEDBACK_TMP"
  fi

  if [ -z "$FEEDBACK" ]; then
    echo "No feedback provided, aborting rejection."
    exit 1
  fi

  # Append feedback (don't overwrite — preserves history across multiple revision rounds)
  {
    echo ""
    echo "## Feedback round — ${NOW}"
    echo "**Rejected at stage:** ${CURRENT_STAGE}"
    echo ""
    echo "$FEEDBACK"
  } >> "$FEEDBACK_FILE"

  jq --arg stage "$REJECT_NEXT" --arg now "$NOW" \
    '.stage = $stage | .updated_at = $now | .history += [{"stage": $stage, "at": $now, "note": "rejected by human with feedback"}]' \
    "$STATUS_FILE" > "${STATUS_FILE}.tmp" && mv "${STATUS_FILE}.tmp" "$STATUS_FILE"

  echo "🔁 ${TICKET_ID} sent back to '${REJECT_NEXT}' with feedback in $(basename "$FEEDBACK_FILE")"

else
  jq --arg stage "$APPROVE_NEXT" --arg now "$NOW" \
    '.stage = $stage | .updated_at = $now | .history += [{"stage": $stage, "at": $now, "note": "approved by human"}]' \
    "$STATUS_FILE" > "${STATUS_FILE}.tmp" && mv "${STATUS_FILE}.tmp" "$STATUS_FILE"

  if [ "$CURRENT_STAGE" = "awaiting_pr_approval" ]; then
    TARGET_DIR="${TICKET_DIR/in-progress/done}"
    mkdir -p .agent/tickets/done
    mv "$TICKET_DIR" "$TARGET_DIR"
    echo "✅ ${TICKET_ID} approved and archived to done/"
  else
    echo "✅ ${TICKET_ID} approved, advanced to '${APPROVE_NEXT}'"
  fi
fi

echo "{\"event\": \"approval_action\", \"ticket_id\": \"${TICKET_ID}\", \"from_stage\": \"${CURRENT_STAGE}\", \"action\": \"${ACTION:-approve}\", \"at\": \"${NOW}\"}" >> .agent/log.jsonl
