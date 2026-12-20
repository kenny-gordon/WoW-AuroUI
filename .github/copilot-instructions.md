# Copilot instructions for AuroUI

AuroUI is a set of World of Warcraft addons written in Lua. Each top-level `Auro*` folder is one addon with its own `.toc` file; AuroEngine is the shared core. `Docs/` holds documentation and `dev/` holds development tooling. CONTRIBUTING.md has the rules: no new modules or engine features before 1.0, and TODOs need an issue number.

## Working with Claude Code

This repo is also worked on by Claude Code, another coding agent. Claude Code may call you from the terminal with `copilot -p "<prompt>"`. Prompts it sends start with `[From Claude Code]`. When you see that prefix, follow these rules:

1. **Do only the task in the prompt.** Don't fix, refactor or reformat anything else, even if you notice problems. List anything else you notice under "Notes" in your reply.
2. **Never commit, push, create branches or change git state.** Claude Code and the user handle git.
3. **Stay inside the files the task needs.** Claude Code may be editing other files at the same time. Don't edit a file unless the task needs it.
4. **Review requests are read-only.** If the prompt asks you to review, check or give an opinion, make no edits at all.
5. **Don't ask follow-up questions.** No one can answer them in this mode. If the task is unclear, pick the most reasonable reading, say which one you picked, and go on.
6. **End every reply with this block**, so Claude Code can read your result reliably:

```
## Result
Status: done | partial | blocked
Files changed: <paths, or "none">
Summary: <1–3 sentences on what you did>
Findings: <for reviews: one per line as path:line: issue; otherwise "none">
Notes: <anything else Claude Code should know, or "none">
```

## Code conventions

- Match the style of the file you are editing: its indentation, naming and comment style.
- Don't add new libraries or dependencies.
- Shared code belongs in AuroEngine. Don't copy helpers between addons.
