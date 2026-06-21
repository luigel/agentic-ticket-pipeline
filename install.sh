#!/bin/bash
# install.sh — installs/updates the agentic ticket pipeline into the current repo.
#
# Usage (from inside the target repo root):
#   curl -fsSL https://raw.githubusercontent.com/luigel/agentic-ticket-pipeline/main/install.sh | bash
#
# Safe to re-run: updates .claude/agents and .claude/commands (the "code" of the
# pipeline) but NEVER touches .agent/tickets/ (your actual ticket data/history)
# unless that folder doesn't exist yet.

set -euo pipefail

REPO_URL="https://github.com/luigel/agentic-ticket-pipeline.git"
BRANCH="main"

echo "📦 Installing agentic ticket pipeline..."

if [ ! -d ".git" ]; then
  echo "⚠️  This doesn't look like a git repo root (no .git found). Run this from your project root."
  exit 1
fi

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

echo "→ Fetching latest version..."
git clone --depth 1 --branch "$BRANCH" --quiet "$REPO_URL" "$TMP_DIR"

# --- .claude: always overwrite. This is "pipeline code", versioned upstream. ---
mkdir -p .claude/agents .claude/commands
cp -f "$TMP_DIR"/.claude/agents/*.md .claude/agents/
cp -f "$TMP_DIR"/.claude/commands/*.md .claude/commands/
echo "✅ .claude/agents and .claude/commands installed (7 agents, 1 command)"

# --- .agent: scripts always overwrite, ticket data NEVER touched. ---
mkdir -p .agent
cp -f "$TMP_DIR"/.agent/run.sh .agent/run.sh
cp -f "$TMP_DIR"/.agent/approve.sh .agent/approve.sh
chmod +x .agent/run.sh .agent/approve.sh
echo "✅ .agent/run.sh and .agent/approve.sh installed"

if [ ! -f ".agent/config.yaml" ]; then
  cp "$TMP_DIR"/.agent/config.yaml .agent/config.yaml
  echo "✅ .agent/config.yaml installed (require_spec_approval: true by default)"
else
  echo "ℹ️  .agent/config.yaml already exists — left untouched (your settings are safe)"
fi

if [ ! -d ".agent/tickets" ]; then
  mkdir -p .agent/tickets/backlog .agent/tickets/in-progress .agent/tickets/done
  touch .agent/tickets/backlog/.gitkeep .agent/tickets/in-progress/.gitkeep .agent/tickets/done/.gitkeep
  echo "✅ .agent/tickets/ scaffolded (backlog, in-progress, done)"
else
  echo "ℹ️  .agent/tickets/ already exists — left untouched (your ticket history is safe)"
fi

if [ ! -f ".agent/log.jsonl" ]; then
  touch .agent/log.jsonl
fi

# --- dependency check, non-fatal ---
echo ""
echo "Checking dependencies:"
for cmd in jq gh claude; do
  if command -v "$cmd" >/dev/null 2>&1; then
    echo "  ✅ $cmd found"
  else
    echo "  ⚠️  $cmd not found — required before running the pipeline"
  fi
done

# --- .gitignore nudge ---
if [ -f ".gitignore" ] && ! grep -q "^\.agent/log\.jsonl$" .gitignore 2>/dev/null; then
  echo ""
  echo "ℹ️  Tip: .agent/tickets/ and .agent/log.jsonl are meant to be committed (they're"
  echo "    your ticket history). Nothing to gitignore here unless you want it private."
fi

echo ""
echo "🎉 Done. Try: claude /new-ticket \"describe a bug or feature\""
echo "    Then:  .agent/run.sh"
