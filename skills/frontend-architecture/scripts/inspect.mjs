#!/usr/bin/env node
// Frontend inspection for any web app with a JS UI (Phoenix, Rails, Django, Laravel, SPA, SSR).
// Read-only, no dependencies (Node >= 18), regex based: treat results as leads to confirm in code.
//
//   node <skill-dir>/scripts/inspect.mjs <out-dir> [--depth N]
//
// Run from the project root. Writes to <out-dir>:
//   stack.md      packages by role, bundlers and configs, built asset sizes
//   modules.md    JS modules (including Phoenix colocated hooks), groups, import graph, cycles
//   contracts.md  client <-> server contracts: LiveView hooks and events, HTTP endpoints called
//   runtime.md    network, sockets, timers, storage, workers, listeners, state stores, 3rd-party scripts
import fs from "node:fs"
import path from "node:path"
import zlib from "node:zlib"

const args = process.argv.slice(2)
const OUT = args.find((a, i) => !a.startsWith("--") && args[i - 1] !== "--depth") || ".review/frontend"
const DEPTH = Number(args[args.indexOf("--depth") + 1]) || 3
const ROOT = process.cwd()
fs.mkdirSync(OUT, { recursive: true })

const SKIP_DIRS = new Set([
  "node_modules", ".git", "_build", "deps", "dist", "build", "out", ".next", ".nuxt", ".svelte-kit",
  ".output", "coverage", "cover", "tmp", ".elixir_ls", ".lexical", ".review", "target", ".turbo",
  "storybook-static", ".cache", ".parcel-cache", "vendor", "bower_components", "__pycache__", ".venv",
])
const SKIP_PATHS = ["priv/static", "public/assets", "public/packs", "public/build", "public/js", "static/dist"]
const JS_EXT = [".js", ".mjs", ".cjs", ".ts", ".mts", ".tsx", ".jsx", ".vue", ".svelte"]
const TPL_EXT = [".heex", ".ex", ".leex", ".eex", ".sface", ".html", ".erb", ".haml", ".slim", ".jinja", ".j2",
  ".hbs", ".twig", ".blade.php", ".php", ".cshtml", ".astro"]
const SERVER_EXT = [".ex", ".exs"]

// ------------------------------------------------------------------ files

const files = []
const vendored = []
;(function walk(dir) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name)
    const rel = path.relative(ROOT, p)
    if (e.isDirectory()) {
      if (e.name === "vendor") vendored.push(rel)
      if (SKIP_DIRS.has(e.name) || SKIP_PATHS.some((s) => rel === s || rel.startsWith(s + "/"))) continue
      walk(p)
    } else if (e.isFile()) files.push(rel)
  }
})(ROOT)

const read = (f) => fs.readFileSync(path.join(ROOT, f), "utf8")
const exists = (f) => fs.existsSync(path.join(ROOT, f))
const size = (f) => fs.statSync(path.join(ROOT, f)).size
const isJs = (f) => JS_EXT.some((x) => f.endsWith(x)) && !f.endsWith(".d.ts") && !/\.min\.[cm]?js$/.test(f)
const isTpl = (f) => TPL_EXT.some((x) => f.endsWith(x))

const stripComments = (s) =>
  s
    .replace(/\/\*[\s\S]*?\*\//g, (m) => m.replace(/[^\n]/g, " "))
    .replace(/(^|[^:"'`\\])\/\/.*$/gm, (m, pre) => pre + " ".repeat(m.length - pre.length))
const lineAt = (text, idx) => text.slice(0, idx).split("\n").length
const cell = (v) => String(v ?? "").replace(/\|/g, "\\|").replace(/\n/g, " ")
const row = (...cs) => `| ${cs.map(cell).join(" | ")} |\n`
const table = (head, rows) =>
  rows.length ? row(...head) + row(...head.map(() => "---")) + rows.map((r) => row(...r)).join("") : "_none found_\n"
const lines = (s) => s.split("\n").length
const uniq = (a) => [...new Set(a)]
const linkList = (sites, max = 4) =>
  sites.length > max ? sites.slice(0, max).join("<br>") + `<br>… +${sites.length - max}` : sites.join("<br>")

// ------------------------------------------------------------------ modules (files + colocated)

const modules = new Map() // id -> {id, file, line, code, kind, lang}
for (const f of files.filter(isJs)) {
  if (size(f) > 1_000_000) continue
  modules.set(f, { id: f, file: f, line: 1, code: stripComments(read(f)), lang: path.extname(f).slice(1) })
}
const COLOCATED = /<script\s+:type=\{\s*Phoenix\.LiveView\.Colocated(Hook|JS)\s*\}([^>]*)>([\s\S]*?)<\/script>/g
for (const f of files.filter((f) => f.endsWith(".ex") || f.endsWith(".heex") || f.endsWith(".exs"))) {
  const text = read(f)
  for (const m of text.matchAll(COLOCATED)) {
    const name = (m[2].match(/name="([^"]+)"/) || [])[1] || `#anon${m.index}`
    const id = `${f}#${name}`
    modules.set(id, {
      id, file: f, line: lineAt(text, m.index), code: stripComments(m[3]), lang: "colocated",
      colocated: m[1], hookName: name,
    })
  }
}

// ------------------------------------------------------------------ aliases and entries

const aliases = [] // [prefix, targetDir]
for (const cfg of files.filter((f) => /(^|\/)(ts|js)config(\.[a-z]+)?\.json$/.test(f))) {
  try {
    const json = JSON.parse(read(cfg).replace(/\/\*[\s\S]*?\*\/|^\s*\/\/.*$/gm, "").replace(/,(\s*[}\]])/g, "$1"))
    const base = path.join(path.dirname(cfg), json.compilerOptions?.baseUrl || ".")
    for (const [k, v] of Object.entries(json.compilerOptions?.paths || {}))
      aliases.push([k.replace(/\*$/, ""), path.join(base, String(v[0]).replace(/\*$/, ""))])
  } catch {}
}
const configExs = exists("config/config.exs") ? read("config/config.exs") : ""
const esbuildBlock = (configExs.match(/config :esbuild,[\s\S]*?(?=\nconfig :|\n#|$)/) || [""])[0]
const entries = new Set()
for (const m of esbuildBlock.matchAll(/~w\(([^)]*)\)[\s\S]*?cd: Path\.expand\("([^"]+)"/g)) {
  const cd = path.normalize(path.join("config", m[2]))
  for (const a of m[1].split(/\s+/)) {
    const al = a.match(/^--alias:([^=]+)=(.*)$/)
    if (al) aliases.push([al[1].endsWith("/") ? al[1] : al[1] + "/", path.join(cd, al[2])])
    else if (a && !a.startsWith("-")) entries.add(path.join(cd, a))
  }
}
for (const cfg of files.filter((f) => /(vite|webpack|rollup|rspack)\.config\.[cm]?[jt]s$/.test(f))) {
  const t = read(cfg)
  for (const m of t.matchAll(/["'`]([^"'`]+\.(?:[cm]?[jt]sx?|vue|svelte))["'`]/g))
    if (exists(path.join(path.dirname(cfg), m[1]))) entries.add(path.normalize(path.join(path.dirname(cfg), m[1])))
  for (const m of t.matchAll(/["'](@[\w-]*|~)["']\s*:\s*(?:path\.resolve\([^,]+,\s*)?["']([^"']+)["']/g))
    aliases.push([m[1] + "/", path.join(path.dirname(cfg), m[2])])
}
aliases.sort((a, b) => b[0].length - a[0].length)
for (let i = aliases.length - 1; i > 0; i--) if (aliases.slice(0, i).some(([a, d]) => a === aliases[i][0] && d === aliases[i][1])) aliases.splice(i, 1)

const tryResolve = (base) => {
  const cands = [base, ...JS_EXT.map((x) => base + x), ...JS_EXT.map((x) => path.join(base, "index" + x))]
  return cands.map((c) => path.normalize(c)).find((c) => modules.has(c))
}
const resolve = (from, spec) => {
  if (spec.startsWith(".")) return { internal: tryResolve(path.join(path.dirname(from), spec)) || null }
  for (const [pre, dir] of aliases)
    if (spec.startsWith(pre)) {
      const hit = tryResolve(path.join(dir, spec.slice(pre.length)))
      if (hit) return { internal: hit }
    }
  if (spec.startsWith("/")) return { internal: tryResolve(spec.slice(1)) || null }
  const pkg = spec.startsWith("@") ? spec.split("/").slice(0, 2).join("/") : spec.split("/")[0]
  return { pkg }
}

// ------------------------------------------------------------------ import graph and classification

const IMPORT_RE = [
  /\bimport\s+(?:type\s+)?(?:[\w*{}\s,$]+\s+from\s+)?["']([^"']+)["']/g,
  /\bexport\s+(?:type\s+)?[\w*{}\s,$]+\s+from\s+["']([^"']+)["']/g,
  /\brequire\(\s*["']([^"']+)["']\s*\)/g,
]
const DYN_RE = /\bimport\(\s*["'`]([^"'`]+)["'`]\s*\)/g
const pkgUse = new Map()
const importedBy = new Map()
for (const m of modules.values()) {
  m.deps = new Set(); m.lazy = new Set(); m.pkgs = new Set(); m.unresolved = new Set()
  const add = (spec, lazy) => {
    const r = resolve(m.file, spec)
    if (r.internal) {
      ;(lazy ? m.lazy : m.deps).add(r.internal)
      if (!importedBy.has(r.internal)) importedBy.set(r.internal, new Set())
      importedBy.get(r.internal).add(m.id)
    } else if (r.pkg) {
      m.pkgs.add(r.pkg)
      if (!pkgUse.has(r.pkg)) pkgUse.set(r.pkg, new Set())
      pkgUse.get(r.pkg).add(m.id)
    } else m.unresolved.add(spec)
  }
  for (const re of IMPORT_RE) for (const x of m.code.matchAll(re)) add(x[1], false)
  for (const x of m.code.matchAll(DYN_RE)) add(x[1], true)
}

const classify = (m) => {
  const c = m.code, f = m.file
  if (/(\.|_)(test|spec)\.[cm]?[jt]sx?$|__tests__|(^|\/)(test|tests|e2e|cypress)\//.test(f)) return "test"
  if (m.colocated) return m.colocated === "Hook" ? "hook (colocated)" : "colocated JS"
  if (entries.has(f)) return "entry"
  if (/\bmounted\s*\(/.test(c) && /\bthis\.el\b/.test(c)) return "LiveView hook"
  if (/\b(configureStore|createSlice|defineStore|createStore|writable|readable|atom|create)\s*\(\s*(\(?\s*set|\{|[\w'"]+\s*,)/.test(c) &&
      /zustand|pinia|redux|svelte\/store|jotai|vuex|nanostores|valtio|mobx/.test([...m.pkgs].join(" "))) return "store"
  if (/\bcreateContext\s*\(/.test(c)) return "context"
  if (/export\s+(default\s+)?function\s+use[A-Z]|export\s+const\s+use[A-Z]\w*\s*=/.test(c)) return "React/Vue hook"
  if (/\.(vue|svelte)$/.test(f) || (/\.[jt]sx$/.test(f) && /<[A-Z]|return\s*\(\s*</.test(c))) return "component"
  if (/customElements\.define|extends\s+(HTMLElement|LitElement)/.test(c)) return "web component"
  if (/\bextends\s+Controller\b/.test(c) && m.pkgs.has("@hotwired/stimulus")) return "Stimulus controller"
  if (/\bfetch\s*\(|axios|new\s+WebSocket|EventSource|\.channel\(|gql`|graphql/.test(c)) return "api/client"
  if (/\.d\.ts$|^\s*export\s+(interface|type)\b/m.test(c) && !/\bfunction\b|=>/.test(c)) return "types"
  return "module"
}
for (const m of modules.values()) m.kind = classify(m)
for (const m of modules.values())
  if (!entries.size && m.kind === "module" && !importedBy.has(m.id) && !m.colocated && m.lang !== "vue" && m.lang !== "svelte")
    m.kind = "entry?"

const group = (m) => {
  if (m.colocated) return "colocated:" + path.dirname(m.file).split("/").slice(0, DEPTH).join("/")
  const parts = path.dirname(m.file).split("/").filter((p) => p !== ".")
  return parts.slice(0, DEPTH).join("/") || "."
}

// Tarjan SCC for cycles
const cycles = (() => {
  let idx = 0; const st = [], on = new Set(), ix = new Map(), low = new Map(), out = []
  const strong = (v) => {
    ix.set(v, idx); low.set(v, idx++); st.push(v); on.add(v)
    for (const w of modules.get(v).deps) {
      if (!ix.has(w)) { strong(w); low.set(v, Math.min(low.get(v), low.get(w))) }
      else if (on.has(w)) low.set(v, Math.min(low.get(v), ix.get(w)))
    }
    if (low.get(v) === ix.get(v)) {
      const c = []; let w
      do { w = st.pop(); on.delete(w); c.push(w) } while (w !== v)
      if (c.length > 1) out.push(c)
    }
  }
  for (const v of modules.keys()) if (!ix.has(v)) strong(v)
  return out
})()

// ------------------------------------------------------------------ stack.md

const ROLES = [
  ["framework", /^(react|react-dom|preact|vue|svelte|solid-js|lit|alpinejs|htmx\.org|@hotwired\/.*|stimulus|phoenix|phoenix_live_view|phoenix_html|live_svelte|live_vue|live_react|next|nuxt|@sveltejs\/kit|payload|@payloadcms\/next|@strapi\/.*|@remix-run\/.*|astro|@inertiajs\/.*|@angular\/core|ember-source|jquery)$/],
  ["state/data", /^(redux|@reduxjs\/.*|react-redux|zustand|jotai|recoil|mobx.*|pinia|vuex|@tanstack\/.*-query|swr|@apollo\/.*|urql|graphql.*|xstate|immer|valtio|nanostores|@trpc\/.*|axios|ky|ofetch)$/],
  ["routing", /^(react-router.*|vue-router|@tanstack\/.*router|wouter|page)$/],
  ["ui/css", /^(tailwindcss|@tailwindcss\/.*|daisyui|bootstrap|@mui\/.*|@chakra-ui\/.*|@radix-ui\/.*|@headlessui\/.*|@heroicons\/.*|heroicons|lucide.*|@fortawesome\/.*|sass|postcss.*|autoprefixer|styled-components|@emotion\/.*|@mantine\/.*|antd|primevue|vuetify|flowbite.*|@floating-ui\/.*|clsx|classnames|tailwind-merge)$/],
  ["build", /^(esbuild|vite|@vitejs\/.*|webpack.*|rollup.*|@rollup\/.*|parcel|turbo|babel.*|@babel\/.*|typescript|tsup|@swc\/.*|rspack|@rspack\/.*|bun-types|@types\/.*|tsx|ts-node|esbuild-.*)$/],
  ["test/quality", /^(eslint.*|@eslint\/.*|@typescript-eslint\/.*|prettier.*|jest.*|vitest|@vitest\/.*|@testing-library\/.*|playwright|@playwright\/.*|cypress|storybook|@storybook\/.*|@biomejs\/.*|stylelint.*|happy-dom|jsdom|msw|husky|lint-staged)$/],
  ["widgets", /^(chart\.js|apexcharts|d3.*|echarts|recharts|@tiptap\/.*|quill|codemirror|@codemirror\/.*|monaco.*|prosemirror.*|leaflet|mapbox-gl|maplibre-gl|three|sortablejs|flatpickr|tom-select|choices\.js|swiper|@fullcalendar\/.*|highlight\.js|prismjs|marked|markdown-it|dompurify|topbar|nprogress)$/],
  ["observability", /^(@sentry\/.*|posthog-js|mixpanel.*|@segment\/.*|@datadog\/.*|logrocket|web-vitals|@amplitude\/.*|@vercel\/analytics|plausible.*|@opentelemetry\/.*|bugsnag.*|@bugsnag\/.*|rollbar)$/],
  ["utils", /^(lodash.*|ramda|date-fns.*|dayjs|moment.*|luxon|zod|yup|valibot|uuid|nanoid|i18next.*|react-i18next|vue-i18n|react-hook-form|formik|@vueuse\/.*)$/],
]
const role = (n) => (ROLES.find(([, re]) => re.test(n)) || ["other"])[0]
const HEAVY = { moment: "~70 KB gz, use date-fns/dayjs/Intl", lodash: "import per-method or use lodash-es", jquery: "usually replaceable by DOM APIs in a LiveView/SPA app", "core-js": "check browserslist; modern targets need little" }

let stack = `# Frontend stack: ${path.basename(ROOT)} — ${new Date().toISOString().slice(0, 10)}\n\n`
const pkgFiles = files.filter((f) => path.basename(f) === "package.json")
const lockOf = (dir) => ["package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "bun.lock"].filter((l) => exists(path.join(dir, l)))
const pkgRows = []
for (const pf of pkgFiles) {
  let j; try { j = JSON.parse(read(pf)) } catch { continue }
  const dir = path.dirname(pf)
  stack += `## ${pf}\n\n- lockfile: ${lockOf(dir).join(", ") || "**none**"} · engines: \`${JSON.stringify(j.engines || {})}\` · type: \`${j.type || "commonjs"}\` · workspaces: \`${JSON.stringify(j.workspaces || [])}\`\n`
  stack += `- scripts: ${Object.entries(j.scripts || {}).map(([k, v]) => `\`${k}\`: \`${v}\``).join(" · ") || "none"}\n\n`
  for (const [kind, deps] of [["dep", j.dependencies], ["dev", j.devDependencies], ["peer", j.peerDependencies]])
    for (const [n, v] of Object.entries(deps || {}))
      pkgRows.push([role(n), n, v, kind, pf, pkgUse.get(n)?.size || 0, HEAVY[n] || (v.startsWith("link:") || v.startsWith("file:") ? "local link" : "")])
}
pkgRows.sort((a, b) => a[0].localeCompare(b[0]) || a[1].localeCompare(b[1]))
stack += "## Packages by role\n\n`Imported by` counts modules that import it (0 = unused, or used only from CSS/config/templates).\n\n"
stack += table(["Role", "Package", "Range", "Kind", "Declared in", "Imported by", "Note"], pkgRows)
const declared = new Set(pkgRows.map((r) => r[1]))
const undeclared = [...pkgUse.keys()].filter((p) => !declared.has(p) && !/^(node:|fs|path|url|http|https|crypto|stream|events|util|os|child_process|zlib|assert|buffer)$/.test(p))
stack += "\n### Imported but not declared in any package.json\n\n" +
  (undeclared.length ? undeclared.map((p) => `- \`${p}\` ← ${[...pkgUse.get(p)].slice(0, 3).join(", ")}`).join("\n") + "\n" : "_none_\n") +
  "\n(Phoenix apps resolve `phoenix*` and `phoenix-colocated/*` through NODE_PATH from deps and _build; that's expected.)\n"

stack += "\n## Build tooling and config files\n\n"
const cfgRe = /(^|\/)(vite|webpack|rollup|rspack|esbuild|tailwind|postcss|babel|svelte|astro|next|nuxt|tsconfig|jsconfig|eslint|\.eslintrc|biome|prettier|\.prettierrc|vitest|jest|playwright|cypress|\.browserslistrc|components)(\.[\w.]+)?$/
stack += files.filter((f) => cfgRe.test(f)).map((f) => `- ${f}`).join("\n") + "\n"
if (esbuildBlock) stack += "\n### Phoenix esbuild config (config/config.exs)\n\n```elixir\n" + esbuildBlock.trim() + "\n```\n"
const twBlock = (configExs.match(/config :tailwind,[\s\S]*?(?=\nconfig :|\n#|$)/) || [""])[0]
if (twBlock) stack += "\n### Phoenix tailwind config\n\n```elixir\n" + twBlock.trim() + "\n```\n"
if (exists("mix.exs")) {
  const al = read("mix.exs").match(/"assets\.[\w.]+":\s*\[[^\]]*\]/g)
  if (al) stack += "\n### mix aliases\n\n" + al.map((a) => `- \`${a.replace(/\s+/g, " ")}\``).join("\n") + "\n"
}
const tsconfigs = files.filter((f) => /(^|\/)tsconfig(\.[a-z]+)?\.json$/.test(f))
for (const t of tsconfigs) stack += `\n- ${t}: strict=${/"strict"\s*:\s*true/.test(read(t))}, checkJs=${/"checkJs"\s*:\s*true/.test(read(t))}, allowJs=${/"allowJs"\s*:\s*true/.test(read(t))}`
for (const v of [".nvmrc", ".node-version", ".tool-versions", "mise.toml"]) if (exists(v)) {
  const n = read(v).split("\n").filter((l) => /node|^v?\d/.test(l)).join("; ")
  if (n) stack += `\n- ${v}: ${n}`
}
stack += `\n- vendored dirs (not analysed): ${vendored.join(", ") || "none"}\n`

const built = []
for (const d of ["priv/static/assets", "public/assets", "public/build", "public/packs", "dist", "build", ".next/static", "static/dist"]) {
  if (!exists(d)) continue
  ;(function w(dir) {
    for (const e of fs.readdirSync(path.join(ROOT, dir), { withFileTypes: true })) {
      const p = path.join(dir, e.name)
      if (e.isDirectory()) w(p)
      else if (/\.(js|mjs|css)$/.test(e.name)) built.push([p, size(p), zlib.gzipSync(fs.readFileSync(path.join(ROOT, p))).length])
    }
  })(d)
}
built.sort((a, b) => b[2] - a[2])
const kb = (n) => (n / 1024).toFixed(1) + " KB"
stack += "\n## Built assets (largest by gzip)\n\n" + (built.length
  ? `Total JS gzip: ${kb(built.filter((b) => /js$/.test(b[0])).reduce((s, b) => s + b[2], 0))} · CSS gzip: ${kb(built.filter((b) => /css$/.test(b[0])).reduce((s, b) => s + b[2], 0))} · files: ${built.length}\n\n` +
    table(["File", "Raw", "Gzip"], built.slice(0, 20).map(([f, r, g]) => [f, kb(r), kb(g)]))
  : "_No build output found. Build the assets (e.g. `mix assets.deploy`, `npm run build`) for sizes; ask first._\n")
fs.writeFileSync(path.join(OUT, "stack.md"), stack)

// ------------------------------------------------------------------ modules.md

const mods = [...modules.values()].sort((a, b) => a.id.localeCompare(b.id))
let md = `# Modules: ${path.basename(ROOT)}\n\n${mods.length} modules (${mods.filter((m) => m.colocated).length} colocated in server templates). Entries: ${[...entries].join(", ") || "inferred (`entry?`)"}.\nAliases: ${aliases.map(([a, d]) => `\`${a}\`→\`${d}\``).join(", ") || "none"}.\n\n`
const kinds = {}
for (const m of mods) kinds[m.kind] = (kinds[m.kind] || 0) + 1
md += "## Kinds\n\n" + table(["Kind", "Count"], Object.entries(kinds).sort((a, b) => b[1] - a[1])) + "\n"
md += "## Modules\n\n" + table(["Module", "Kind", "Lines", "Imports (internal)", "Lazy imports", "Packages", "Imported by", "Unresolved"],
  mods.map((m) => [m.colocated ? `${m.file}:${m.line} ${m.hookName}` : m.id, m.kind, lines(m.code), m.deps.size, [...m.lazy].join(", "),
    [...m.pkgs].join(", "), importedBy.get(m.id)?.size || 0, [...m.unresolved].join(", ")]))

const gEdges = new Map()
for (const m of mods) for (const d of [...m.deps, ...m.lazy]) {
  const a = group(m), b = group(modules.get(d))
  if (a === b) continue
  const k = a + "\t" + b
  gEdges.set(k, (gEdges.get(k) || 0) + 1)
}
const groups = {}
for (const m of mods) (groups[group(m)] ||= []).push(m)
md += "\n## Groups\n\n" + table(["Group", "Modules", "Lines", "Kinds"], Object.entries(groups).sort().map(([g, ms]) =>
  [g, ms.length, ms.reduce((s, m) => s + lines(m.code), 0), uniq(ms.map((m) => m.kind)).join(", ")]))
const id = (s) => "n_" + s.replace(/[^A-Za-z0-9]/g, "_")
const topPkgs = [...pkgUse.entries()].sort((a, b) => b[1].size - a[1].size).slice(0, 12)
md += "\n## Flowchart (groups → groups and top packages)\n\nRaw input for the diagrams; condense before putting it in the report.\n\n```mermaid\nflowchart LR\n"
for (const g of Object.keys(groups)) md += `  ${id(g)}["${g}"]\n`
for (const [k, n] of gEdges) { const [a, b] = k.split("\t"); md += `  ${id(a)} -->|${n}| ${id(b)}\n` }
md += '  subgraph pkgs["packages"]\n' + topPkgs.map(([p]) => `    ${id("pkg_" + p)}(["${p}"])\n`).join("") + "  end\n"
for (const [p, users] of topPkgs) for (const g of uniq([...users].map((u) => group(modules.get(u))))) md += `  ${id(g)} -.-> ${id("pkg_" + p)}\n`
md += "```\n"
md += "\n## Import cycles\n\n" + (cycles.length ? cycles.map((c) => `- ${c.join(" → ")}`).join("\n") + "\n" : "_none_\n")
md += "\n## Largest modules\n\n" + table(["Module", "Lines", "Kind"], mods.slice().sort((a, b) => lines(b.code) - lines(a.code)).slice(0, 15).map((m) => [m.id, lines(m.code), m.kind]))
const orphans = mods.filter((m) => !importedBy.has(m.id) && !["entry", "entry?", "test", "hook (colocated)", "colocated JS", "component", "LiveView hook"].includes(m.kind))
md += "\n## Not imported anywhere (dead code or loaded another way)\n\n" + (orphans.length ? orphans.map((m) => `- ${m.id} (${m.kind})`).join("\n") + "\n" : "_none_\n")
fs.writeFileSync(path.join(OUT, "modules.md"), md)

// ------------------------------------------------------------------ contracts.md

const scan = (fileList, re, pick = (m) => m[1]) => {
  const hits = []
  for (const f of fileList) {
    const t = read(f)
    for (const m of t.matchAll(re)) hits.push({ name: pick(m), site: `${f}:${lineAt(t, m.index)}` })
  }
  return hits
}
const scanModules = (re, pick = (m) => m[1]) => {
  const hits = []
  for (const m of modules.values()) for (const x of m.code.matchAll(re))
    hits.push({ name: pick(x), site: `${m.file}:${m.line + lineAt(m.code, x.index) - 1}`, mod: m })
  return hits
}
const isPhoenix = exists("mix.exs") && /:phoenix_live_view|:phoenix\b/.test(read("mix.exs"))
const serverFiles = files.filter((f) => SERVER_EXT.some((x) => f.endsWith(x)) && !f.startsWith("test/"))
const tplFiles = files.filter(isTpl)
let ct = `# Client ↔ server contracts: ${path.basename(ROOT)}\n\n`

if (isPhoenix) {
  const hookDefs = []
  for (const m of modules.values()) {
    if (m.colocated === "Hook") hookDefs.push({ name: m.hookName, site: `${m.file}:${m.line}`, mod: m, scope: m.hookName.startsWith(".") ? m.file : null })
    else if (!m.colocated) for (const re of [/(?:Hooks|hooks)\.(\w+)\s*=\s*\{/g, /(?:const|let|var)\s+(\w+)\s*=\s*\{(?=[\s\S]{0,600}?\bmounted\s*\()/g])
      for (const x of m.code.matchAll(re)) hookDefs.push({ name: x[1], site: `${m.file}:${lineAt(m.code, x.index)}`, mod: m, scope: null })
  }
  const hookUses = scan(tplFiles, /phx-hook=(?:"([^"]+)"|\{?\s*"([^"]+)")/g, (m) => m[1] || m[2])
  const usesOf = (d) => hookUses.filter((u) => u.name === d.name && (!d.scope || u.site.startsWith(d.scope + ":")) ||
    (d.scope && u.name.endsWith(d.name) && u.name !== d.name))
  const inHook = (d, re) => d.mod ? uniq([...d.mod.code.matchAll(re)].map((x) => x[1] || x[2])) : []
  ct += "## LiveView hooks\n\n" + table(["Hook", "Defined at", "Used in (phx-hook)", "pushes", "handles", "reads dataset", "cleans up?"],
    hookDefs.map((d) => [d.name, d.site, linkList(usesOf(d).map((u) => u.site)) || "**unused**",
      inHook(d, /pushEvent(?:To)?\(\s*(?:[^,'"]+,\s*)?["']([^"']+)["']/g).join(", "),
      inHook(d, /handleEvent\(\s*["']([^"']+)["']/g).join(", "),
      inHook(d, /dataset\.(\w+)|getAttribute\(\s*["']data-([\w-]+)["']/g).join(", "),
      d.mod && /(window|document|document\.body)\.addEventListener|setInterval|new \w+Observer|\.subscribe\(/.test(d.mod.code)
        ? (/\bdestroyed\s*\(/.test(d.mod.code) ? "has destroyed()" : "**global listener/interval/observer, no destroyed()**") : ""]))
  const defined = new Set(hookDefs.map((d) => d.name))
  const undefinedUses = hookUses.filter((u) => !defined.has(u.name) && !hookDefs.some((d) => u.name.endsWith(d.name)))
  ct += "\n### phx-hook names with no definition found\n\n" + (undefinedUses.length ? undefinedUses.map((u) => `- \`${u.name}\` at ${u.site} (maybe from a dep, e.g. colocated in a library)`).join("\n") + "\n" : "_none_\n")

  const clientSends = [
    ...scanModules(/pushEvent(?:To)?\(\s*(?:[^,'"]+,\s*)?["']([^"']+)["']/g),
    ...scan(tplFiles, /phx-(?:click|submit|change|blur|focus|keydown|keyup|window-keydown|window-keyup|click-away|viewport-top|viewport-bottom)="([^"{]+)"/g),
    ...scan(tplFiles, /JS\.push\(\s*"([^"]+)"/g),
  ]
  const serverHandles = scan(serverFiles, /def\s+handle_event\(\s*"([^"]+)"/g)
  const catchAll = scan(serverFiles, /def\s+handle_event\(\s*[a-z_]\w*\s*,/g, () => "*")
  const serverPushes = scan(serverFiles, /push_event\(\s*(?:[\w.@]+\s*,\s*)?"([^"]+)"/g)
  const clientListens = [...scanModules(/handleEvent\(\s*["']([^"']+)["']/g), ...scanModules(/addEventListener\(\s*["']phx:([^"']+)["']/g)]
  const BUILTIN = /^(lv:.*|page-loading-(start|stop)|before-navigate|navigate|live_reload:.*|exec|js:.*|live-file-.*)$/
  const names = uniq([...clientSends, ...serverHandles, ...serverPushes, ...clientListens].map((h) => h.name)).sort()
  const at = (hs, n) => hs.filter((h) => h.name === n).map((h) => h.site)
  ct += `\n## LiveView events\n\nClient → server: \`phx-*\` bindings, \`JS.push\`, \`pushEvent\`. Server → client: \`push_event\` → \`handleEvent\` or a \`phx:\` window listener.\nCatch-all \`handle_event(var, ...)\` clauses: ${catchAll.length} (${linkList(catchAll.map((c) => c.site), 3)}); events they may cover show as "check".\nTemplates with \`phx-click={...}\` expressions or names built at runtime aren't seen.\n\n`
  ct += table(["Event", "Client sends", "Server handles", "Server pushes", "Client listens", "Status"], names.map((n) => {
    const s = at(clientSends, n), h = at(serverHandles, n), p = at(serverPushes, n), l = at(clientListens, n)
    if (BUILTIN.test(n)) return [n, linkList(s), linkList(h), linkList(p), linkList(l), "LiveView built-in"]
    const status = [s.length && !h.length ? (catchAll.length ? "check: no literal handler" : "**sent, no handler**") : "",
      p.length && !l.length ? "**pushed, no listener**" : "", l.length && !p.length ? "listener, never pushed" : "",
      h.length && !s.length ? "handler, no client sender found" : ""].filter(Boolean).join("; ") || "ok"
    return [n, linkList(s), linkList(h), linkList(p), linkList(l), status]
  }))
  const channels = scanModules(/\.channel\(\s*["'`]([^"'`]+)/g)
  if (channels.length) ct += "\n## Phoenix channels joined from JS\n\n" + table(["Topic", "Site"], channels.map((c) => [c.name, c.site]))
}

const http = scanModules(/\b(?:fetch|axios(?:\.\w+)?|ky(?:\.\w+)?|\$fetch|ofetch|\$\.(?:ajax|get|post|getJSON))\(\s*(["'`])([^"'`]+)\2/g, (m) => m[2])
ct += "\n## HTTP endpoints called from the client\n\nURL literals only; URLs built in variables appear in runtime.md under network.\n\n" +
  table(["URL / path", "Sites"], Object.entries(http.reduce((a, h) => ((a[h.name] ||= []).push(h.site), a), {})).map(([u, s]) => [u, linkList(s)]))
const gql = scanModules(/(?:gql|graphql)`\s*(query|mutation|subscription)\s+(\w+)/g, (m) => `${m[1]} ${m[2]}`)
if (gql.length) ct += "\n## GraphQL operations\n\n" + table(["Operation", "Site"], gql.map((g) => [g.name, g.site]))
const props = scan(tplFiles, /<\.(svelte|vue|react)\s+name="([^"]+)"/g, (m) => `${m[1]}:${m[2]}`)
if (props.length) ct += "\n## Server-rendered framework islands (live_svelte / live_vue / live_react)\n\n" + table(["Component", "Site"], props.map((p) => [p.name, p.site]))
fs.writeFileSync(path.join(OUT, "contracts.md"), ct)

// ------------------------------------------------------------------ runtime.md

const CATS = [
  ["network", /\b(fetch\(|axios|XMLHttpRequest|navigator\.sendBeacon|\$\.ajax)/g],
  ["sockets/streams", /\b(new\s+WebSocket|new\s+EventSource|new\s+Socket\(|new\s+LiveSocket\(|\.channel\(|new\s+BroadcastChannel)/g],
  ["timers", /\b(setInterval|setTimeout|requestAnimationFrame|requestIdleCallback)\s*\(/g],
  ["storage", /\b(localStorage|sessionStorage|indexedDB|document\.cookie|caches\.open)\b/g],
  ["workers", /\b(new\s+Worker|new\s+SharedWorker|navigator\.serviceWorker|importScripts)\b/g],
  ["global listeners", /\b(window|document)\.addEventListener\(\s*["'`]([\w:-]+)/g],
  ["observers", /\bnew\s+(MutationObserver|IntersectionObserver|ResizeObserver|PerformanceObserver)\b/g],
  ["globals", /\bwindow\.(\w+)\s*=(?!=)/g],
  ["state", /\b(configureStore|createSlice|defineStore|createStore|createContext|writable|readable|atom|signal|reactive|ref)\s*\(/g],
  ["dom html sinks", /\.(innerHTML|outerHTML)\s*=|insertAdjacentHTML\(|document\.write\(|dangerouslySetInnerHTML|v-html=|\{@html\s|\beval\(|new\s+Function\(/g],
]
let rt = `# Client runtime: ${path.basename(ROOT)}\n\nCounts per module, then every site. Removal counts help spot leaks: listeners or intervals added without a matching removal.\n\n`
const counts = mods.map((m) => [m.id, ...CATS.map(([, re]) => (m.code.match(re) || []).length),
  (m.code.match(/removeEventListener|clearInterval|clearTimeout|disconnect\(\)|cancelAnimationFrame/g) || []).length])
  .filter((r) => r.slice(1).some((n) => n > 0))
rt += table(["Module", ...CATS.map(([c]) => c), "removals"], counts)
for (const [cat, re] of CATS) {
  const hits = scanModules(re, (m) => m[0].trim().slice(0, 60))
  if (cat === "state" && hits.length > 60) { rt += `\n## ${cat}\n\n${hits.length} sites (mostly Vue \`ref\`/\`reactive\`); see the counts above.\n`; continue }
  rt += `\n## ${cat}\n\n` + (hits.length ? hits.slice(0, 80).map((h) => `- ${h.site} \`${h.name.replace(/`/g, "'")}\``).join("\n") + (hits.length > 80 ? `\n- … +${hits.length - 80}` : "") + "\n" : "_none_\n")
}
const urls = uniq(mods.flatMap((m) => [...m.code.matchAll(/https?:\/\/([a-z0-9.-]+\.[a-z]{2,})/gi)].map((x) => x[1])))
rt += "\n## Hosts referenced from JS\n\n" + (urls.length ? urls.map((u) => `- ${u}`).join("\n") + "\n" : "_none_\n")
const tplScripts = scan(tplFiles, /<script\b([^>]*)>/g, (m) => m[1].trim()).filter((s) => !/Colocated/.test(s.name))
rt += "\n## <script> tags in templates and HTML\n\nExternal `src` = third-party code running with the app's privileges; inline scripts need CSP `unsafe-inline` or nonces.\n\n" +
  table(["Attributes", "Site"], tplScripts.slice(0, 60).map((s) => [s.name.slice(0, 120) || "(inline)", s.site]))
const csp = scan(files.filter((f) => /\.(ex|exs|rb|py|js|ts|php|conf|toml|json|ya?ml)$/.test(f) && !f.includes("node_modules")),
  /content[-_]security[-_]policy|put_secure_browser_headers/gi, (m) => m[0])
rt += "\n## Content-Security-Policy\n\n" + (csp.length ? csp.slice(0, 10).map((c) => `- ${c.site} \`${c.name}\``).join("\n") + "\n" : "_no CSP configuration found_\n")
fs.writeFileSync(path.join(OUT, "runtime.md"), rt)

console.log(`inspect: ${mods.length} modules (${mods.filter((m) => m.colocated).length} colocated), ${pkgRows.length} declared packages, ` +
  `${cycles.length} cycles, phoenix=${isPhoenix} -> ${OUT}`)
