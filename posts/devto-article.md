---
title: "From Azure DevOps ticket to pull request: an agent skill that stops short of merge"
published: false
description: An agent workflow that reads an Azure DevOps work item, guides a coding agent through implementation, validates the changes, and opens a PR — plus the false-green bug I found while making it portable.
tags: ai, devops, powershell, productivity
---

I have a slash command that takes an Azure DevOps work item and walks it to a
pull request: fetch the story, cut the branch, make the change, validate it,
commit, open the PR. It saved me the fifteen minutes of ceremony that starts
every ticket.

The workflow is packaged as an **agent skill**: markdown instructions for the
coding agent, supported by PowerShell scripts for operations that need
deterministic behaviour. The scripts automate Azure DevOps and git ceremony;
**they do not generate application code** — the coding agent does that.

Then I noticed it had been telling me a comforting lie.

## The workflow

```text
Azure DevOps work item
        │
        ▼
Summarise acceptance criteria
        │
        ▼
Identify repository
        │
        ▼
Create or reuse branch
        │
        ▼
Agent implements the change
        │
        ▼
Build / test / manual validation
        │
        ▼
Human approval
        │
        ▼
Commit, push and create PR
```

## The bug

My validation script looked reasonable. Find the solution for the current repo,
restore, build, run tests, report JSON:

```powershell
if (-not $solution) {
    $result.build = "n/a"
    $result.test = "n/a"
    $result.passed = $true        # <-- here
    $result.errors = @("No solution configured - perform manual review.")
    $result | ConvertTo-Json -Depth 4
    exit 0
}
```

One of my three repos is SQL scripts. No solution file, nothing to compile. So
the script took the early exit, set `passed = true`, and handed the agent a
green light. The agent, quite reasonably, reported "validation passed" and moved
on to opening the pull request.

The note about manual review was right there in `errors`. Nobody read it,
because `passed: true` is the field that decides what happens next. A repo with
zero verification was reporting the same result as a repo with a full build and
test run.

That's not an AI problem. That's a design problem I would have caught in a code
review of somebody else's script. I only found it because I was refactoring the
thing for an unrelated reason.

## The unrelated reason

The skill worked, but only for me. Product defaults lived in the scripts. Repo
names were hardcoded in a PowerShell hashtable. The "where to look for this
kind of bug" guidance named my own controllers and JavaScript folders. It was
less a tool than a diary entry that happened to execute.

So I split it into three layers, and that split is the part worth stealing:

| Layer | Holds | Changes |
|-------|-------|---------|
| Skill + scripts | The workflow and the Azure DevOps / git mechanics | Almost never |
| `config.json` | Org, project, base branch, repo paths, how each repo is validated | Per machine |
| `profiles/<name>.md` | Where code lives, how to search it, local conventions | Per product |

The rule I used to decide what goes where: **if it's deterministic, put it in a
script; if it's judgment, put it in markdown; if it's specific to one product,
put it in a profile.**

Scripts are terrible at judgment. Models are terrible at doing the same
mechanical thing identically forty times. Neither is good at remembering that in
*this* codebase the data layer is three folders over. So stop asking them to.

## What that looks like

Before, the repo map lived in code:

```powershell
function Get-RepoDefaults {
    param([string]$RepoName)
    $map = @{
        "Company-Service" = @{ solution = "Company.Service.sln"; pathKey = "servicePath" }
        "Company-Web"     = @{ solution = "Company.Web.sln";     pathKey = "webPath" }
        "Company-DB"      = @{ solution = $null;                 pathKey = "dbPath" }
    }
    return $map[$RepoName]
}
```

After, it lives in config, and the script asks a question instead of knowing an
answer:

```json
{
  "organization": "contoso",
  "project": "Atlas",
  "baseBranch": "main",
  "repos": {
    "Atlas-Api": { "path": "C:\\src\\atlas-api", "kind": "dotnet", "solution": "Atlas.Api.sln" },
    "Atlas-Web": { "path": "C:\\src\\atlas-web", "kind": "node" },
    "Atlas-Db":  { "path": "C:\\src\\atlas-db",  "kind": "manual", "solution": null }
  }
}
```

Configuration holds no credentials. Authentication is supplied exclusively
through `AZURE_DEVOPS_PAT` in the environment — the scripts do not read a PAT
from `config.json`.

That `kind` field is the fix for the false green. Validation dispatches on it
rather than assuming everything is a .NET solution:

| `kind` | Runs |
|--------|------|
| `dotnet` | restore, build, test |
| `node` | `npm run build` / `npm test` (overridable) |
| `custom` | whatever command you name |
| `manual` | nothing — and says so |

And the manual branch now refuses to claim success:

```powershell
"manual" {
    $result.build = "n/a"
    $result.requiresManualReview = $true
    $result.errors += "No automated validation for this repo kind - perform a manual review and report what you checked."
    break
}
```

`passed` stays `false`. The JSON also carries
`status: "manual-review-required"`. The agent has to surface it and tell me what
it actually looked at. A separate field for "a human needs to check this" beats
overloading the pass flag, because the pass flag is load-bearing.

Exit code `0` means the validator **finished**, not that the change is green.
Consumers must read `status` / `passed` / `requiresManualReview`.

## Scripts talk in JSON

Every script prints one JSON object and nothing else:

```json
{
  "repository":   "Atlas-Api",
  "configured":   true,
  "kind":         "dotnet",
  "solution":     "C:\\src\\atlas-api\\Atlas.Api.sln",
  "baseBranch":   "main",
  "profile":      "example-atlas",
  "validate":     "dotnet build C:\\src\\atlas-api\\Atlas.Api.sln"
}
```

Two reasons. The obvious one is that a model parses a small object more reliably
than 400 lines of MSBuild output, and every line of build log it reads is a line
of context it can't spend on your actual bug. The less obvious one is that it
gives *you* a debugging surface. When something misbehaves, you run
`detect-repo.ps1` and immediately see whether the skill resolved the repo, the
solution, the base branch and the profile you expected. Most of the "the agent
did something weird" moments turn out to be "the agent was handed the wrong
config."

## What the profile is for

The profile is the part people skip, and it's the part that makes the difference
between an agent that finds your bug in two searches and one that greps your
whole repo for eight minutes:

```markdown
## Search budget

1. Keywords from the title -> controller action -> client-side caller -> data layer
2. Max 5 targeted searches before summarizing findings
3. Check a sibling endpoint for the binding convention before changing a signature
4. Skip build output and lockfiles unless the story is about them
5. Prefer `git log -S "<symbol>"` over broad directory scans
```

That's not automation, it's the tribal knowledge you'd give a new hire in their
first week. It's product-specific, it changes as the codebase changes, and it
has no business being in a script. Mine lives in a file the repo never sees.

## Who this is for

This is useful for teams that already have reasonably consistent repository
conventions, build commands, and pull-request practices. It is less suitable for
tickets that span several loosely related repositories or require major
architectural decisions before implementation.

## Permissions and data exposure

Work-item titles, descriptions, acceptance criteria, internal URLs and assignee
names are passed into the agent context. Review your organisation's AI and
source-code policies before using the workflow with company repositories.

## The honest caveats

Three things I'd want to know before adopting someone else's version of this.

**The checkpoints are guidance, not enforcement.** My skill says to stop after
fetching the story and after implementing, and wait for me. Sometimes the model
runs three steps and then pauses. Markdown cannot make a model stop; only the
harness can. I keep the checkpoints because they help, but I don't pretend
they're a gate, and I watch the first few runs on any new project.

**It never merges.** No auto-complete, no auto-approve, no `git add .` — only
files named for the story get staged. Branch creation refuses a dirty tree. PR
creation refuses `main` / the target branch / a branch that doesn't match the
work item. The value here is in removing ceremony, not review. An agent that
opens a PR saves me fifteen minutes; an agent that merges one costs me a
weekend, eventually.

**It's Windows and Azure DevOps only.** PowerShell scripts, ADO REST API. The
shape ports to GitHub or Jira, the code doesn't. This is a Cursor-first agent
skill using the open Agent Skills format — not a ChatGPT Skill upload.

## The takeaway

The refactor I set out to do was "make this reusable." The bug I actually fixed
was a status field that lied. Those turned out to be the same work, because the
thing that hid the bug — a special case for one repo, buried in a function that
knew too much about one product — is exactly the thing that made the skill
unportable.

If you've built agent tooling that only you can run, try the split: mechanics in
scripts, judgment in markdown, product knowledge in a profile you don't publish.
You'll find at least one lie of your own on the way through.

My biggest takeaway: be more suspicious of green automation states than red
ones. Failures announce themselves. False successes just quietly become your
default.

The code is on GitHub: [start-story](https://github.com/mrlokeshagarwal/start-story).
