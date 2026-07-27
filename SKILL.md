---
name: start-story
description: >-
  Use when starting or resuming work on an Azure DevOps work item that should
  end in a pull request, e.g. /start-story <id>, an ADO story/bug URL, or a
  branch named <prefix>/<id>-*.
disable-model-invocation: true
---

# Start Story

Fetch → branch → agent implements → validate → PR.
**Manual review only** (no merge, no auto-review).

PowerShell scripts handle deterministic Azure DevOps and git operations. The
coding agent performs the actual implementation using this skill and the
product profile.

**Announce:** "Using the start-story skill."

## Usage

```
/start-story 1234
/start-story 1234 --from validate
/start-story 1234 --pr-only
```

`--from <step>` skips earlier steps. `--pr-only` = push (if needed) + create PR.

## Hard rules

- Never merge / auto-complete / auto-review PRs.
- Never commit secrets or files matching `ignorePaths` in config unless the user asks.
- Never `git add .` — stage specific story files only.
- One PR per repo. Stop and ask if AC is ambiguous or multi-repo scope is unclear.
- PowerShell commits: `git commit -m "title" -m "body"` (no bash HEREDOC).
- Auth via `AZURE_DEVOPS_PAT` only — never put a PAT in config files; the scripts do not read one from there.

## Config

All project-specific values live in `config.json` next to this skill (copy
`config.example.json`): organization, project, base branch, branch prefix,
per-repo paths / kind / validation. Scripts read config only — nothing is
hardcoded. Run `detect-repo.ps1` to see what resolved.

Product knowledge (repo map, where to search, local conventions) lives in
`profiles/<name>.md`, selected by `profile` in config or by project name.

## Checkpoints (wait for user)

| After | Show | Wait for |
|-------|------|----------|
| Step 1 | Story summary + proposed repo(s) | `continue` |
| Step 3 | Root cause + files changed | before validate/commit |
| Step 4 | Validation result | before commit/push/PR |

## Progress

```
- [ ] 1 Fetch  - [ ] 2 Branch  - [ ] 3 Implement
- [ ] 4 Validate  - [ ] 5 Commit/push  - [ ] 6 PR  - [ ] 7 Handoff
```

### 1 — Fetch

```powershell
powershell -NoProfile -File ~/.cursor/skills/start-story/scripts/fetch-work-item.ps1 -WorkItemId <ID>
```

Present: ID, title, state, type, description, AC. Classify which repo(s) the
story touches — read the profile named by `detect-repo.ps1` if unsure.
Closed/Done → confirm first. **Checkpoint.**

### 2 — Branch

```powershell
powershell -NoProfile -File ~/.cursor/skills/start-story/scripts/create-branch.ps1 -WorkItemId <ID> -Title "<title>"
powershell -NoProfile -File ~/.cursor/skills/start-story/scripts/detect-repo.ps1
powershell -NoProfile -File ~/.cursor/skills/start-story/scripts/status-summary.ps1
```

Requires a clean working tree before switching. An existing local or remote
`<prefix>/<id>-*` branch is reused automatically.

### 3 — Implement (agent)

Scope to the story only; match existing patterns in that repo. Follow the
profile's search budget so exploration stays bounded. The scripts do **not**
write application code — you do. **Checkpoint** with root cause + file list.

### 4 — Validate

```powershell
powershell -NoProfile -File ~/.cursor/skills/start-story/scripts/validate.ps1
```

Dispatches on the repo's `kind` (dotnet / node / custom / manual). Fix until
`status` is `passed`. If `status` is `manual-review-required`, state what you
reviewed by hand. Exit code 0 means the validator finished — always read
`status` / `passed` / `requiresManualReview`. Do not dump full build logs —
use the script JSON. **Checkpoint.**

### 5 — Commit / push

Only after user approval (or an explicit full end-to-end run):

```powershell
git add <story-files>
git commit -m "fix: <summary> (#<id>)" -m "<why>"
git push -u origin HEAD
```

### 6 — PR

```powershell
powershell -NoProfile -File ~/.cursor/skills/start-story/scripts/create-pr.ps1 `
  -WorkItemId <ID> -Title "<title>" -Description "<summary + test plan>"
```

Add `-DryRun` to preview without creating anything. The script rejects PRs
from the target/`main`/`master` branch and from branches that do not match the
work item id. It skips duplicates if an active PR already exists.

### 7 — Handoff

```
Story #<id>: <title>
Branch: <branch>
PR(s): <url(s)>
Validation: status from validate.ps1
Ready for manual review. NOT merged.
```

## Resources (read only when needed)

- Product profile: `profiles/<name>.md` (path comes from `detect-repo.ps1`)
- New project setup: [setup.md](setup.md)
- ADO API (script failures only): [reference.md](reference.md)
