# Distribution Setup

This turns the pipeline into a one-line install for any of your repos:

```bash
curl -fsSL https://raw.githubusercontent.com/luigel/agentic-ticket-pipeline/main/install.sh | bash
```

## One-time setup

1. **Create a private repo** on GitHub, e.g. `agentic-ticket-pipeline`.

2. **Push this folder's contents** to it:

   ```bash
   cd agentic-ticket-pipeline-dist   # this folder
   git init -b main
   git add -A
   git commit -m "Initial pipeline"
   git remote add origin https://github.com/luigel/agentic-ticket-pipeline.git
   git push -u origin main
   ```

3. **Edit `install.sh`** — replace the placeholder at the top:

   ```bash
   REPO_URL="https://github.com/luigel/agentic-ticket-pipeline.git"
   ```

   with your actual repo URL, then commit and push that change.

4. Since the repo is private, plain `curl` to `raw.githubusercontent.com` won't
   work without auth. Two ways to handle that:

   **Option A — make this one repo public.** It's pipeline tooling, not your
   actual business code — nothing sensitive in agent prompts or scripts. This
   is what makes the one-liner curl command work exactly as written above.

   **Option B — keep it private, use `gh` instead of curl:**

   ```bash
   gh repo clone luigel/agentic-ticket-pipeline /tmp/atp && bash /tmp/atp/install.sh
   ```

   This requires `gh auth login` once on each machine, but never exposes the
   repo publicly. Update `install.sh`'s clone line to use `gh repo clone`
   instead of `git clone` if you go this route, or just leave `git clone` —
   it'll work fine too since your local git is already authenticated via `gh`
   or SSH keys for private repos you own.

## Using it day to day, across repos

In any project you want this in:

```bash
cd ~/code/some-laravel-saas
curl -fsSL https://raw.githubusercontent.com/luigel/agentic-ticket-pipeline/main/install.sh | bash
```

Re-run the same command any time you update agent prompts upstream — it pulls
the latest `.claude/agents/*.md` and `.agent/*.sh`, and never touches
`.agent/tickets/` if it already exists in that repo.

## Updating the pipeline itself

When you want to tweak an agent's behavior (say, `qa-tester.md`), edit it in
the `agentic-ticket-pipeline` source repo, commit, push — then re-run the
install one-liner in whichever project repos you want the update applied to.
You don't edit `.claude/agents/*.md` directly inside project repos anymore
once this is set up; treat those as generated/synced files, the source of
truth lives in `agentic-ticket-pipeline`.

## Versioning (optional, worth adding once this stabilizes)

If you want repos pinned to a known-good version instead of always tracking
`main`:

- Tag releases in the source repo: `git tag v1.0 && git push --tags`
- Change `install.sh`'s `BRANCH="main"` to a version you pass as an argument,
  e.g. `install.sh v1.0`, defaulting to `main` if omitted.
  Not necessary for solo use across repos you control, but useful if this ever
  becomes a team-shared tool later.
