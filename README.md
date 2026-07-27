# start-story

A **Cursor-first** [agent skill](https://agentskills.io/specification) that
reads an Azure DevOps work item, guides a coding agent through implementation,
validates the resulting changes, and creates a pull request — while keeping a
human in the loop at every decision point.

The PowerShell scripts automate ceremony (fetch, branch, build, PR). **They do
not generate application code** — the coding agent does that, following
`SKILL.md` and an optional product profile.

It **never merges, never auto-approves, and never runs** `git add .`.

[![Tests](https://github.com/mrlokeshagarwal/start-story/actions/workflows/tests.yml/badge.svg)](https://github.com/mrlokeshagarwal/start-story/actions/workflows/tests.yml)

```
/start-story 1234
```

```jsonc
// scripts/detect-repo.ps1 - what the agent resolves before touching anything
{
  "repository":   "Atlas-Api",
  "configured":   true,
  "kind":         "dotnet",
  "solution":     "C:\\src\\atlas-api\\Atlas.Api.sln",
  "baseBranch":   "main",
  "branchPrefix": "story",
  "profile":      "example-atlas",
  "validate":     "dotnet build C:\\src\\atlas-api\\Atlas.Api.sln"
}
```

## Why this exists

Every story starts with the same ceremony: open the work item, read the
acceptance criteria, figure out which repo it touches, cut a branch with the
right name, build, commit with the right message, open a PR against the right
base, link the work item. None of that is thinking. All of it is easy to get
subtly wrong at 5pm on a Friday.

The interesting part isn't the automation, it's the split:

| Layer | Holds | Changes when |
|-------|-------|--------------|
| `SKILL.md` + `scripts/` | The workflow, the safety rules, the Azure DevOps and git mechanics | Almost never |
| `config.json` | Org, project, base branch, repo paths, how each repo is validated | Per machine / per project |
| `profiles/<name>.md` | Where code lives, how to search it, local conventions | Per product |

Mechanics go in scripts because scripts are deterministic. Judgment stays in
markdown because judgment is what the model is for. Product knowledge sits in a
profile so the same skill works on your next project.

## Requirements

- Windows with PowerShell 5.1+ (currently Windows-first — see
  [Limitations](#limitations))
- Git, and `dotnet` / `npm` if you use those validation kinds
- An Azure DevOps PAT exported as `AZURE_DEVOPS_PAT` with **Work Items (Read)**
  and **Code (Read & Write)** — credentials are not read from config files
- [Cursor](https://cursor.com) (primary). The open Agent Skills `SKILL.md`
  format may work in other harnesses; this package is not a ChatGPT Skill
  upload and does not include `agents/openai.yaml`

## Install

```powershell
git clone https://github.com/mrlokeshagarwal/start-story.git
cd start-story
./install.ps1            # add -WhatIf to preview
```

That copies the skill to `~/.cursor/skills/start-story` and the slash command to
`~/.cursor/commands`. For a different harness that reads the same skill layout:

```powershell
./install.ps1 -SkillsRoot "$HOME/.claude/skills" -CommandsRoot "$HOME/.claude/commands"
```

Then configure:

```powershell
cd ~/.cursor/skills/start-story
cp config.example.json config.json
$env:AZURE_DEVOPS_PAT = "<your-pat>"
```

Minimum viable `config.json` (no secrets):

```json
{
  "organization": "contoso",
  "project": "Atlas",
  "baseBranch": "main",
  "repos": {
    "Atlas-Api": { "path": "C:\\src\\atlas-api", "kind": "dotnet", "solution": "Atlas.Api.sln" }
  }
}
```

Verify without side effects:

```powershell
cd C:\src\atlas-api
powershell -NoProfile -File ~/.cursor/skills/start-story/scripts/detect-repo.ps1
powershell -NoProfile -File ~/.cursor/skills/start-story/scripts/validate.ps1 -SkipTests
```

Full options are in [setup.md](setup.md).

## The workflow

| Step | What happens | Stops for you |
|------|--------------|---------------|
| 1 Fetch | Pull the work item, present title / state / description / AC | after |
| 2 Branch | Clean tree required; `story/<id>-<slug>` from an updated base (`--ff-only`) | |
| 3 Implement | Coding agent changes code, guided by the profile's search budget | after |
| 4 Validate | Build and test according to the repo's `kind` | after |
| 5 Commit | Named files only, conventional message with the work item id | |
| 6 PR | Branch must match the work item; `-DryRun` supported; no duplicates | |
| 7 Handoff | Branch, PR URL, validation status, explicitly not merged | |

## Validation kinds

Each repo declares how it should be verified. This matters more than it sounds:
a repo with no build step should not report success.

| `kind` | Runs |
|--------|------|
| `dotnet` | `dotnet restore` → `build` → `test` (tests skipped when there is no `*Tests*.csproj`) |
| `node` | `buildCommand` then `testCommand`, defaulting to `npm run build/test --if-present` |
| `custom` | Your `validateCommand`, verbatim |
| `manual` | Nothing — `status: manual-review-required`, `passed: false` |

Omit `kind` and it is inferred: a solution means `dotnet`, a `package.json`
means `node`, anything else is `manual`.

**Exit code 0 means the validator finished**, not that the change is green.
Always read `status` / `passed` / `requiresManualReview` in the JSON.

## Scripts

Every script prints a single JSON object to stdout, so the agent can read a
result without a build log ending up in its context.

| Script | Purpose |
|--------|---------|
| `fetch-work-item.ps1` | Work item fields, HTML stripped but structure preserved |
| `create-branch.ps1` | Create / reuse the story branch (rejects dirty trees) |
| `detect-repo.ps1` | Everything the skill resolved from config |
| `status-summary.ps1` | Dirty files, split into "yours" and "never commit these" |
| `validate.ps1` | Build / test by repo kind |
| `create-pr.ps1` | Open a PR after branch checks; skip duplicates; `-DryRun` |

## Safety model

- No merge, no auto-complete, no auto-approve — the PR is handed to a human.
- No `git add .`; only files named for the story get staged.
- Branch creation refuses a dirty working tree and updates the base with
  `git pull --ff-only`.
- PR creation refuses the target branch, `main`/`master`, and branches that do
  not match the work item id.
- `ignorePaths` (env files, build output, local settings) are reported
  separately by `status-summary.ps1` so they never get swept into a commit.
- `create-pr.ps1` refuses to open a second PR for a branch that already has one.
- Auth is environment-only (`AZURE_DEVOPS_PAT`); the PAT is not read from
  `config.json`. `config.json` is git-ignored and holds project/machine settings.

## Who this is for

Teams that already have reasonably consistent repository conventions, build
commands, and pull-request practices. It is less suitable for tickets that span
several loosely related repositories or require major architectural decisions
before implementation.

Work-item titles, descriptions, acceptance criteria, internal URLs, and
assignee names are passed into the agent context. Review your organisation's AI
and source-code policies before using the workflow with company repositories.

## Tests

```powershell
./tests/run-tests.ps1
```

No dependencies — config resolution, repo/kind inference, ignore matching,
branch naming, PR branch guards, validation status, dirty-tree rejection, and
profile lookup are covered by a self-contained runner that also runs in CI.

## Limitations

Worth knowing before you adopt it:

- **Currently Windows-first.** Custom, Node and validation commands are executed
  through `cmd /c`, and installation paths follow Windows conventions. The
  markdown workflow itself is portable, but the bundled scripts currently
  require Windows PowerShell or PowerShell on Windows.
- **The checkpoints are guidance, not enforcement.** A model can and sometimes
  does run several steps before pausing. Treat the stop points as strong hints,
  not guarantees, and keep watching the first few runs.
- **Azure DevOps only.** The workflow shape would port to GitHub or Jira, but
  the scripts speak the ADO REST API.
- **No state machine.** `--from <step>` and `--pr-only` re-enter the workflow,
  but nothing on disk records which steps were approved.
- **Validation output may enter the agent context.** Failed builds/tests include
  a truncated command capture in the JSON `errors` field. Ensure build and test
  commands do not print credentials or other secrets.

## Contributing

Issues and PRs welcome — especially a bash/pwsh-cross-platform port, more
validation kinds, and profiles for other stacks. Keep product-specific details
out of the repo: they belong in your local `config.json` and a private profile.

## License

MIT — see [LICENSE](LICENSE).
