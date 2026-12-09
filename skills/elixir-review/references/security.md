# Security

Priority 2. References: EEF Security WG "Web Application Security Best Practices for BEAM" (security.erlef.org), the Phoenix security guide (hexdocs.pm/phoenix/security.html), and the Paraxial Sobelow guide (github.com/paraxialio/sobelow_guide).

## How to hunt

- Start from the attack surface: `router.ex` pipelines and scopes, `live_session` + `on_mount` hooks, channels/sockets, the GraphQL schema, webhook endpoints, and API pipelines.
- For each entry point, follow user input to the data access layer and ask: **who is allowed, and where is that enforced?**
- Triage Sobelow output with three questions: does user input reach the flagged call? Is it validated? Is the impact real?

## Checklist

### Authorization

- [ ] Every entry point checks authorization: controller actions, **each** LiveView `handle_event` and `handle_params` (not only `mount`/`on_mount`), GraphQL resolvers and mutations, channel `join`/`handle_in`, Oban jobs enqueued from user input.
- [ ] IDOR: lookups are scoped to the current user or tenant (Phoenix 1.8 `scope`, `where: x.user_id == ^user.id`, Ash policies with `actor`). `phx-value-*`, params and GraphQL IDs are untrusted.
- [ ] Ash: `authorize?: false`, `bypass` policies, actions without policies, `Ash.read!` without `actor:`, and policies that only check `actor_present()`.
- [ ] Admin routes sit behind an authenticated **and** role-checked pipeline. LiveDashboard and Oban Web are behind auth.
- [ ] Mass assignment: `cast/3` permitted fields don't include `role`, `admin`, `tenant_id`/`org_id`, `balance`, `verified`, `confirmed_at`, `user_id`. Ash `accept` lists are just as narrow.

### Injection and unsafe calls

- [ ] No `String.to_atom/1` on input (atom-table exhaustion). Use `String.to_existing_atom/1` or explicit mapping.
- [ ] No `:erlang.binary_to_term/1` without `[:safe]` on untrusted data, and preferably none at all. No `Code.eval_*`.
- [ ] `fragment/1` uses `?` placeholders, never string interpolation. Same for `Ecto.Adapters.SQL.query` with interpolation.
- [ ] `System.cmd`, `:os.cmd` and `Port.open` take no user-controlled arguments.
- [ ] No `raw/1` or `Phoenix.HTML.raw` on user content. Markdown is rendered with sanitization (HtmlSanitizeEx). `href` values don't accept `javascript:`.
- [ ] File paths are not built from params (traversal). `send_file`/`send_download` use whitelisted paths.
- [ ] SSRF: HTTP calls to user-provided URLs (webhooks, link previews, imports, LLM tool URLs) are allowlisted or block private/link-local IPs, and redirects are limited.

### GraphQL (Absinthe)

- [ ] Complexity analysis is on (`analyze_complexity: true`, `max_complexity`), `token_limit` is set, and depth is limited.
- [ ] Introspection is disabled or restricted in production, if the API is not public.
- [ ] Authorization happens in middleware or resolvers per field, not only at the top-level query. Dataloader sources are scoped to the actor.

### Secrets, sessions, transport

- [ ] Secrets are read in `config/runtime.exs` from env. Nothing is committed (`grep` for keys in `config/*.exs`, `.env` in git, test fixtures).
- [ ] `filter_parameters` covers password, token, secret, api_key and authorization. Loggers and telemetry don't print PII, tokens or full request bodies.
- [ ] Session cookie has `secure`, `http_only` and `same_site`, and is signed/encrypted. `:protect_from_forgery` is in browser pipelines. CORS is not `*` with credentials. `force_ssl`/HSTS in production.
- [ ] Login, reset, OTP and invite endpoints are rate-limited (Hammer, PlugAttack). Tokens are hashed at rest and expire (as `phx.gen.auth` does). Sessions are revoked on password change.
- [ ] Uploads: size and type limits (LiveView `allow_upload` `max_file_size`, `accept`), no user-controlled storage keys, served from a separate domain or with `content-disposition: attachment`.
- [ ] Webhooks verify the signature before parsing or acting, and compare in constant time (`Plug.Crypto.secure_compare`).

### Dependencies and environment

- [ ] `mix deps.audit` and `mix hex.audit` are clean. Packages that are retired or unmaintained are flagged.
- [ ] Dev-only tools are not in production: Tidewave, `phoenix_live_reload`, dev MCP servers, and the `/dev` routes are `only: :dev` / `if Application.compile_env(:app, :dev_routes)`.
- [ ] Distributed Erlang: the cookie is not the default, and EPMD and the distribution ports are not exposed publicly.

## Sweep (cheap pass over all files)

`String.to_atom(`, `binary_to_term(`, `Code.eval`, `System.cmd(`, `raw(`, `fragment("...#{`, `authorize?: false`, `cast(` lists containing role/admin/tenant fields, `def handle_event` in modules with no authorization call nearby, hard-coded secrets in `config/`.
