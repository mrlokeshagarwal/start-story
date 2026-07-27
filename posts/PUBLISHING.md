# Publishing checklist

## Before you push the repo

- [ ] Replace `<you>` in `README.md` install instructions with your GitHub handle.
- [ ] Replace `YOUR_GITHUB` in `posts/devto-article.md` with your handle.
- [ ] Confirm `LICENSE` copyright name is correct (already set to Lokesh Agarwal).
- [ ] Confirm no `config.json` exists in the repo folder (it is git-ignored, but check).
- [ ] Confirm `profiles/` contains only `template.md` and `example-atlas.md` —
      any real product profile stays out of the repo.
- [ ] Confirm `config.example.json` has **no** `pat` field.
- [ ] Run `./tests/run-tests.ps1`; all tests should pass.
- [ ] `git init && git add -A && git status` — read the file list before the first commit.
- [ ] Check Git history as well as the current files for accidentally committed secrets.

Suggested first commit and push:

```powershell
git init -b main
git add -A
git commit -m "feat: portable Azure DevOps story-to-PR agent skill"
git remote add origin https://github.com/mrlokeshagarwal/start-story.git
git push -u origin main
```

Repo settings worth setting: description ("Cursor-first agent skill that takes an Azure DevOps work item to a reviewed pull request"), topics (`ai`, `agent-skills`, `azure-devops`, `powershell`, `cursor`, `devops`), and check that the Actions tab shows the `tests` workflow green.

## Before you publish the article

- [ ] Replace `YOUR_GITHUB` in `devto-article.md`.
- [ ] Set `published: true` when you're ready (leave `false` to preview first).
- [ ] Optional: add a `cover_image` URL to the front matter (omit the key if unused).
- [ ] Re-read for anything identifying: employer, product names, internal
      hostnames, work item numbers, colleague names. The draft uses a fictional
      "Atlas" product for this reason.
- [ ] If you add screenshots, screenshot the fictional config or redact — real
      `fetch-work-item.ps1` output can contain a work item title, an internal URL,
      and an assignee's name.
- [ ] Confirm the employer allows publication of tooling derived from internal work.

Dev.to accepts the front matter in `devto-article.md` directly: paste the whole
file into a new post, or connect the repo via Dev.to's GitHub integration.

## Ordering

1. Push the GitHub repo and wait for CI green.
2. Publish the dev.to article.
3. Post to LinkedIn; put the article link in the **first comment**, not the body.
