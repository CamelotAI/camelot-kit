# Contributing to CamelotKit

## Rules for every addon

1. **Self-contained:** one folder per addon (`skills/<name>/`, `rules/<pack>/`, `prompts/<name>/`) with its own `README.md`.
2. **Works with more than one tool:** skills use the open Agent Skills format (`SKILL.md` with `name` and `description` frontmatter). Don't hard-code one vendor's tool names or model IDs in the workflow. Describe roles instead (e.g. "fast model", "strong model"), and add per-tool notes where they help.
3. **Safe by default:** read-only unless the addon exists to change code. Never push, post or touch production without an explicit user confirmation step. No secrets in the repo.
4. **Portable scripts:** plain `bash` that runs on macOS's bash 3.2 and on Linux. Call `git diff` with `--no-ext-diff`. Check scripts with `bash -n` and, if you have it, `shellcheck`.
5. **Tested on a real repo:** say in the PR which project and which agent tool you tried it with.

## Adding a skill

```
skills/<name>/
  SKILL.md          frontmatter: name, description (when to use it), optional compatibility
  README.md         install, invoke per tool, layout
  scripts/          optional helpers
  references/       optional checklists, templates, loaded on demand
```

Add a row to the skills table in the root `README.md` and an entry in `CHANGELOG.md`.
