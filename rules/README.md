# Rules

Rule packs for a project's `.camelot/rules/` folder.

Camelot doesn't auto-discover rule files. A rule reaches the agent only when the prompt template for the task's stage mentions it with an `@` reference, e.g. `@.camelot/rules/coding-style.md`. The default templates already mention three file names:

| Stage | Rule files mentioned by default |
|---|---|
| `planning` | none |
| `execution` | `feature-workflow.md`, `coding-style.md` |
| `pr_review` | `pr-workflow.md`, `coding-style.md` |

To use any other file name, add an `@` mention to the template under **/prompts** in Camelot. See Camelot's guide, "The `.camelot` folder".

## Layout for a pack

```
rules/<pack-name>/
  README.md            what the pack is for, which stage templates must mention which files
  <rule-file>.md       one or more rule files, copied into .camelot/rules/
```

No packs yet. Contributions welcome.
