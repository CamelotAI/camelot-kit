# Prompts

Stage prompt templates for Camelot. Camelot picks a template by the task's stage (`planning`, `execution`, `pr_review`, or a custom stage) and renders placeholders such as `{{title}}`, `{{description}}` and `{{plan}}`. Then it hands the result to the agent CLI. `@path` mentions pass through untouched, and the CLI inlines those files.

## Layout for a template

```
prompts/<name>/
  README.md        stage, what it changes compared with the default template, required rules or skills
  template.md      the template body, pasted into /prompts in the Camelot UI
```

A template that relies on a skill (e.g. "use the elixir-review skill in pr mode") should say so in its README. That skill must be installed into the project with `install.sh --project`.

No templates yet. Contributions welcome.
