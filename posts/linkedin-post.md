# LinkedIn post

Shorter, first-person, one idea. Post the text below; link the dev.to article in
the first comment (LinkedIn suppresses posts with outbound links in the body).

---

My AI coding agent reported a successful build on a repository it had never built.

I created an agent skill that takes an Azure DevOps work item through a repeatable workflow:

Ticket → branch → implementation → validation → pull request.

The PowerShell scripts handle ceremony. The coding agent writes the code. The skill never merges.

One of the repositories contained only SQL scripts. It had no solution file and no automated build. My original validator treated “nothing failed” as “validation passed” and returned:

passed: true

That was a false green state.

While making the skill reusable, I realised the portability problem and the validation problem had the same cause: too much product-specific knowledge was buried inside deterministic scripts.

I redesigned it around three layers:

• Mechanics in scripts — Git, Azure DevOps APIs, builds and PR creation
• Judgment in markdown — implementation decisions and workflow guidance
• Product knowledge in profiles — repository structure, search strategy and local conventions

Manual repositories now return:

status: manual-review-required
passed: false
requiresManualReview: true

The skill also never merges, never auto-approves and never uses git add . . It creates a PR and hands control back to a human reviewer.

My biggest takeaway: be more suspicious of green automation states than red ones. Failures are visible. False successes quietly become normal.

I have published the complete design, code and lessons learned in the comments.

#AI #DevOps #SoftwareEngineering #AzureDevOps
