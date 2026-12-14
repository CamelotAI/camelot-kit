# Stack and outside dependencies (report sections 1 and 2)

Input: `stack.md` and `runtime.md` (from `scripts/inspect.mjs`), every `package.json`, bundler
configs, the root layout template (`root.html.heex`, `application.html.erb`, `base.html`,
`index.html`, `app/layout.tsx`).

## 1. Frameworks, rendering model and build

Start by naming the **rendering model**, because every later judgement depends on it:

| Model | Signs |
|---|---|
| Server-rendered + live updates | Phoenix LiveView, Hotwire/Turbo, Livewire, htmx. JS is hooks and small widgets |
| Server-rendered + islands | live_svelte/live_vue/live_react, Inertia.js, Astro islands, Stimulus controllers |
| SPA | One HTML shell, a client router, all data over an API |
| SSR/full-stack JS | Next.js, Nuxt, SvelteKit, Remix: server and client in one JS app |

Many repos hold more than one (a LiveView app plus a Next.js CMS or admin). Treat each `package.json`
with its own entry points as a separate frontend, and report each one.

Then list, per frontend: framework and version, state/data libraries, router, CSS system (Tailwind
version, component kit), bundler and how it's run (Phoenix `esbuild`/`tailwind` Hex wrappers, Vite,
webpack, Next), TypeScript and its `strict` setting, package manager and lockfile, Node version and
where it's pinned, and the test and lint tooling.

**Look for:**

- No lockfile, or several lockfiles in one folder.
- Two libraries for one job (two date libraries, two chart libraries, jQuery next to a framework).
- Packages declared but never imported (`Imported by` = 0; check CSS `@import`/`@plugin`, config files
  and templates before calling one unused), and imports with no declaration.
- Heavy or legacy packages (`moment`, full `lodash`, `jquery`) in the client bundle.
- The bundler target, splitting and minification. Phoenix: is `--splitting --format=esm` on? Are
  `mix assets.deploy` digests and `phx-track-static` set up?
- TypeScript present but `strict` off, or JS-only with no type checking or linting at all.
- Node versions that differ between `.tool-versions`/`.nvmrc`, CI and the Dockerfile.
- Built asset sizes (if a build exists): total JS gzip over ~200 KB for a server-rendered app, or over
  ~350 KB for an SPA's first route, needs a reason.

## 2. Outside dependencies of the client

Build one table:

| Service | Kind | Reached from | How (SDK, script tag, fetch, socket) | Config / key exposure | Consent needed? |
|---|---|---|---|---|---|

Kinds: own backend API, third-party API, analytics, error tracking, CDN script, fonts, maps, payments,
auth provider, websocket/realtime, CMS.

Sources: `runtime.md` (hosts referenced from JS, `<script>` tags, network, sockets), `contracts.md`
(HTTP endpoints), `stack.md` (observability packages), and the root layout.

**Look for:**

- Third-party `<script src>` without `integrity` or a pinned version. Each one runs with the app's
  full privileges.
- Secrets in client code: env vars exposed to the browser (`VITE_*`, `NEXT_PUBLIC_*`,
  `import.meta.env`, `process.env.*` in client modules) that hold API keys meant for servers.
- No Content-Security-Policy, or one that needs `unsafe-inline`/`unsafe-eval` because of inline
  scripts.
- Analytics or tracking that loads before consent, where GDPR or similar rules apply.
- Client calls straight to third-party APIs that should go through the backend (rate limits, keys,
  CORS).
- Fonts and icons from external CDNs (privacy, a render-blocking request) instead of self-hosted.
