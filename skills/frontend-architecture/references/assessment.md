# Assessment format

Every section of the report (stack, outside dependencies, client data model, interactions, modules and
hooks, client async work) ends with the same three blocks. This file defines them; the area references list what
to look for.

## Strengths

Things the project does well, that a change should keep. Each one names its evidence:

```
- **Hooks live next to their markup.** All 15 LiveView hooks are colocated
  (`lib/app_web/components/ui/chart.ex:276`), so a component and its JS change in one place.
```

Two to six per section. Don't pad: "uses Phoenix" is not a strength, "every LiveView mounts through one
`on_mount` auth hook" is.

## Weaknesses

Problems with a **consequence**, each tied to code or config:

```
- **[Medium] The chart library ships in the main bundle.** `assets/js/app.js:3` imports
  `apexcharts` statically: ~140 KB gzip on every page, though only 2 pages draw charts.
```

Impact levels:

| Level | Meaning |
|---|---|
| **High** | Will cause an outage, data loss, money loss or a security hole, or blocks the next big change |
| **Medium** | Costs speed, reliability or developer time every week |
| **Low** | Friction, inconsistency, missing docs |

No consequence, no weakness. Style issues that a formatter or Credo enforces are not architecture.

## Recommendations

One per weakness that's worth fixing, plus optional improvements, in priority order:

```
1. **Load charts on demand** (fixes: chart library in main bundle · effort S). Use
   `import("./charts")` in the hook's `mounted()` and build with `--splitting --format=esm`.
```

Effort: **S** (under a day), **M** (a few days), **L** (a week or more, or needs a migration plan).
A recommendation says what to change and roughly how, not just "improve X". Name the library or
pattern if one fits (e.g. colocated hooks, `JS` commands, dynamic `import()`, TanStack Query).

## Confidence

Mark anything you inferred without reading the code that proves it, e.g. "(inferred from config, not
traced)". If the script couldn't run (no Node), say which sections rely on reading the code alone.
