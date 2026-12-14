# Introspects a compiled Elixir project: Ash resources, Ecto schemas, Oban workers, Oban
# config and cron, AshOban triggers, Phoenix routes. Read-only: it loads modules, it does not
# start the application or touch a database.
#
#   mix run --no-start <skill-dir>/scripts/introspect.exs <out-dir>
#
# Writes to <out-dir>: schemas.md, er-overview.mmd, er-<group>.mmd, jobs.md, routes.md.

defmodule ArchIntrospect do
  def main([out | _]), do: run(out)
  def main([]), do: run(".architecture")

  defp run(out) do
    File.mkdir_p!(out)
    apps = project_apps()
    Enum.each(apps, &Application.load/1)

    modules =
      apps
      |> Enum.flat_map(fn app -> Application.spec(app, :modules) || [] end)
      |> Enum.uniq()
      |> Enum.filter(&Code.ensure_loaded?/1)
      |> Enum.sort()

    ash = Enum.filter(modules, &ash_resource?/1)
    ecto = Enum.filter(modules -- ash, &ecto_schema?/1)
    entities = Enum.map(ash, &ash_entity/1) ++ Enum.map(ecto, &ecto_entity/1)

    write(out, "schemas.md", schemas_md(entities))
    write_er(out, entities)
    write(out, "jobs.md", jobs_md(apps, modules, ash))
    write(out, "routes.md", routes_md(modules))

    IO.puts(
      "introspect: #{length(ash)} Ash resources, #{length(ecto)} Ecto schemas, " <>
        "#{Enum.count(modules, &oban_worker?/1)} Oban workers, apps #{inspect(apps)} -> #{out}"
    )
  end

  defp project_apps do
    if Mix.Project.umbrella?(),
      do: Mix.Project.apps_paths() |> Map.keys() |> Enum.sort(),
      else: [Mix.Project.config()[:app]]
  end

  defp write(out, name, iodata), do: File.write!(Path.join(out, name), iodata)

  # ---------------------------------------------------------------- entities

  defp ash_resource?(m) do
    Code.ensure_loaded?(Ash.Resource.Info) and function_exported?(m, :spark_dsl_config, 0) and
      Ash.Resource.Info.resource?(m)
  end

  defp ecto_schema?(m),
    do: function_exported?(m, :__schema__, 1) and function_exported?(m, :__struct__, 0)

  defp ash_entity(r) do
    dl = Ash.Resource.Info.data_layer(r)
    domain = Ash.Resource.Info.domain(r)

    %{
      module: r,
      kind: if(Ash.Resource.Info.embedded?(r), do: "Ash embedded", else: "Ash"),
      group: if(domain, do: short(domain), else: namespace(r)),
      store: dl |> inspect() |> String.replace_suffix(".DataLayer", ""),
      table: ash_table(r, dl),
      source: source(r),
      fields:
        Enum.map(Ash.Resource.Info.attributes(r), fn a ->
          %{
            name: a.name,
            type: type_name(a.type, a.constraints),
            null: a.allow_nil?,
            pk: a.primary_key?,
            note: if(a.public?, do: "", else: "private")
          }
        end),
      rels:
        Enum.map(Ash.Resource.Info.relationships(r), fn rel ->
          %{
            name: rel.name,
            kind: rel.type,
            target: rel.destination,
            src_key: rel.source_attribute,
            dst_key: rel.destination_attribute,
            through: Map.get(rel, :through),
            null: Map.get(rel, :allow_nil?, true)
          }
        end),
      extra: [
        {"actions",
         Ash.Resource.Info.actions(r) |> Enum.map(&"#{&1.type}:#{&1.name}") |> Enum.join(", ")},
        {"calculations",
         Ash.Resource.Info.calculations(r) |> Enum.map(& &1.name) |> Enum.join(", ")},
        {"aggregates", Ash.Resource.Info.aggregates(r) |> Enum.map(& &1.name) |> Enum.join(", ")},
        {"identities",
         Ash.Resource.Info.identities(r)
         |> Enum.map(&"#{&1.name}(#{Enum.join(&1.keys, ",")})")
         |> Enum.join(", ")},
        {"policies", policies(r)},
        {"extensions", Spark.extensions(r) |> Enum.map(&short/1) |> Enum.join(", ")}
      ]
    }
  end

  defp policies(r) do
    if Code.ensure_loaded?(Ash.Policy.Info) and
         Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(r),
       do: "#{length(Ash.Policy.Info.policies(r))} policies",
       else: "no Ash.Policy.Authorizer"
  end

  defp ash_table(r, dl) do
    info = Module.concat(dl, Info)

    cond do
      Code.ensure_loaded?(info) and function_exported?(info, :table, 1) -> info.table(r)
      true -> nil
    end
  rescue
    _ -> nil
  end

  defp ecto_entity(m) do
    source = m.__schema__(:source)

    %{
      module: m,
      kind: if(source, do: "Ecto", else: "Ecto embedded"),
      group: namespace(m),
      store: if(source, do: "Ecto", else: "embedded"),
      table: source,
      source: source(m),
      fields:
        Enum.map(m.__schema__(:fields), fn f ->
          %{
            name: f,
            type: type_name(m.__schema__(:type, f), []),
            null: nil,
            pk: f in m.__schema__(:primary_key),
            note: ""
          }
        end),
      rels:
        Enum.map(m.__schema__(:associations), fn a ->
          assoc = m.__schema__(:association, a)

          %{
            name: a,
            kind: ecto_assoc_kind(assoc),
            target: assoc.related,
            src_key: assoc.owner_key,
            dst_key: assoc.related_key,
            through: Map.get(assoc, :join_through) || Map.get(assoc, :through),
            null: true
          }
        end) ++
          Enum.map(m.__schema__(:embeds), fn e ->
            emb = m.__schema__(:embed, e)

            %{
              name: e,
              kind: :"embeds_#{emb.cardinality}",
              target: emb.related,
              src_key: e,
              dst_key: nil,
              through: nil,
              null: true
            }
          end),
      extra: [
        {"virtual fields", virtual_fields(m)},
        {"redacted", m.__schema__(:redact_fields) |> Enum.join(", ")}
      ]
    }
  end

  defp virtual_fields(m) do
    m.__schema__(:virtual_fields) |> Enum.join(", ")
  rescue
    _ -> ""
  end

  defp ecto_assoc_kind(%{__struct__: s} = a) do
    case s |> Module.split() |> List.last() do
      "BelongsTo" -> :belongs_to
      "Has" -> if a.cardinality == :one, do: :has_one, else: :has_many
      "HasThrough" -> :has_through
      "ManyToMany" -> :many_to_many
      other -> String.to_atom(Macro.underscore(other))
    end
  end

  defp type_name({:array, t}, c), do: "{:array, #{type_name(t, c[:items] || [])}}"
  defp type_name({:parameterized, {mod, params}}, _), do: param_type(mod, params)
  defp type_name({:parameterized, mod, params}, _), do: param_type(mod, params)
  defp type_name({:map, t}, _), do: "{:map, #{type_name(t, [])}}"

  defp type_name(t, c) when is_atom(t) do
    name =
      t |> inspect() |> String.replace_prefix("Ash.Type.", "") |> String.replace_prefix(":", "")

    case c[:one_of] || c[:values] do
      vals when is_list(vals) and vals != [] -> "#{name}(#{Enum.join(vals, "|")})"
      _ -> name
    end
  end

  defp type_name(t, _), do: inspect(t)

  defp param_type(Ecto.Enum, %{mappings: m}), do: "Enum(#{m |> Keyword.keys() |> Enum.join("|")})"
  defp param_type(mod, _), do: short(mod)

  # ---------------------------------------------------------------- schemas.md

  defp schemas_md(entities) do
    [
      "# Data model\n\n",
      "## Summary\n\n",
      "| Module | Kind | Group | Store | Table | Fields | Relationships | Defined in |\n|---|---|---|---|---|---|---|---|\n",
      Enum.map(entities, fn e ->
        row([
          inspect(e.module),
          e.kind,
          e.group,
          e.store,
          e.table,
          length(e.fields),
          length(e.rels),
          e.source
        ])
      end),
      entities
      |> Enum.group_by(& &1.group)
      |> Enum.sort()
      |> Enum.map(fn {group, es} ->
        ["\n## ", to_string(group), "\n", Enum.map(es, &entity_md/1)]
      end)
    ]
  end

  defp entity_md(e) do
    [
      "\n### ",
      inspect(e.module),
      "\n\n",
      "#{e.kind} · store `#{e.store}` · table `#{e.table || "-"}` · `#{e.source}`\n\n",
      "| Field | Type | Null | PK | Note |\n|---|---|---|---|---|\n",
      Enum.map(e.fields, fn f ->
        row([f.name, "`#{f.type}`", null_mark(f.null), if(f.pk, do: "PK", else: ""), f.note])
      end),
      if(e.rels == [],
        do: [],
        else: [
          "\n| Relationship | Kind | Target | Keys | Through |\n|---|---|---|---|---|\n",
          Enum.map(e.rels, fn r ->
            row([
              r.name,
              r.kind,
              inspect(r.target),
              "#{r.src_key} → #{r.dst_key}",
              if(r.through, do: inspect(r.through), else: "")
            ])
          end)
        ]
      ),
      e.extra
      |> Enum.reject(fn {_, v} -> v in ["", nil] end)
      |> Enum.map(fn {k, v} -> "\n- **#{k}:** #{v}" end),
      "\n"
    ]
  end

  defp null_mark(true), do: "yes"
  defp null_mark(false), do: "no"
  defp null_mark(nil), do: "?"

  # ---------------------------------------------------------------- Mermaid ER

  defp write_er(out, entities) do
    stored = Enum.reject(entities, &(&1.kind =~ "embedded"))
    names = Map.new(entities, &{&1.module, er_name(&1)})
    edges = er_edges(stored, names)

    write(out, "er-overview.mmd", [
      "erDiagram\n",
      Enum.map(stored, &["  ", names[&1.module], " {\n  }\n"]) |> drop_empty_blocks(),
      edges
    ])

    stored
    |> Enum.group_by(& &1.group)
    |> Enum.each(fn {group, es} ->
      mods = MapSet.new(es, & &1.module)

      local_edges =
        er_edges(es, names)
        |> Enum.filter(&(&1 != ""))

      outside =
        es
        |> Enum.flat_map(& &1.rels)
        |> Enum.map(& &1.target)
        |> Enum.reject(&MapSet.member?(mods, &1))
        |> Enum.uniq()

      file =
        "er-" <>
          (group |> to_string() |> String.replace(~r/[^A-Za-z0-9]+/, "_") |> Macro.underscore()) <>
          ".mmd"

      write(out, file, [
        "erDiagram\n",
        Enum.map(es, fn e ->
          [
            "  ",
            names[e.module],
            " {\n",
            Enum.map(e.fields, fn f ->
              fk =
                if Enum.any?(e.rels, &(&1.kind == :belongs_to and &1.src_key == f.name)),
                  do: " FK",
                  else: ""

              pk = if f.pk, do: " PK", else: ""
              key = if pk != "" and fk != "", do: " PK, FK", else: pk <> fk
              "    #{er_type(f.type)} #{f.name}#{key}\n"
            end),
            "  }\n"
          ]
        end),
        Enum.map(
          outside,
          &"  #{Map.get(names, &1, er_ident(short(&1)))} {\n    external from_other_group\n  }\n"
        ),
        local_edges
      ])
    end)
  end

  defp drop_empty_blocks(iodata),
    do: iodata |> IO.iodata_to_binary() |> String.replace(" {\n  }\n", "\n")

  defp er_edges(entities, names) do
    fks =
      for e <- entities,
          r <- e.rels,
          r.kind == :belongs_to,
          into: MapSet.new(),
          do: {e.module, r.src_key, r.target}

    entities
    |> Enum.flat_map(fn e -> Enum.map(e.rels, &{e, &1}) end)
    |> Enum.flat_map(fn {e, r} ->
      a = names[e.module]
      b = Map.get(names, r.target, er_ident(short(r.target)))

      case r.kind do
        :belongs_to ->
          [
            {{b, a, r.src_key},
             "  #{b} #{if r.null, do: "|o", else: "||"}--o{ #{a} : \"#{r.name}\"\n"}
          ]

        k when k in [:has_many, :has_one] ->
          if MapSet.member?(fks, {r.target, r.dst_key, e.module}),
            do: [],
            else: [
              {{a, b, r.dst_key},
               "  #{a} ||--#{if k == :has_one, do: "o|", else: "o{"} #{b} : \"#{r.name}\"\n"}
            ]

        :many_to_many ->
          [{{Enum.sort([a, b]), r.through}, "  #{a} }o--o{ #{b} : \"#{r.name}\"\n"}]

        _ ->
          []
      end
    end)
    |> Enum.uniq_by(&elem(&1, 0))
    |> Enum.map(&elem(&1, 1))
  end

  defp er_name(e), do: er_ident(e.table || short(e.module))
  defp er_ident(s), do: s |> to_string() |> String.replace(~r/[^A-Za-z0-9_]/, "_")

  defp er_type(t) do
    t
    |> String.replace(~r/\(.*\)/, "")
    |> String.replace(~r/([A-Z]\w*\.)+/, "")
    |> String.replace(~r/[^A-Za-z0-9_]+/, "_")
    |> String.trim("_")
  end

  # ---------------------------------------------------------------- jobs.md

  defp oban_worker?(m) do
    behaviours = m.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()

    Enum.any?(behaviours, &(&1 in [Oban.Worker, Oban.Pro.Worker])) and
      function_exported?(m, :__opts__, 0)
  end

  defp jobs_md(apps, modules, ash) do
    workers = Enum.filter(modules, &oban_worker?/1)

    instances =
      for app <- apps,
          {key, conf} <- Application.get_all_env(app),
          oban_conf?(conf),
          do: {app, key, conf}

    sources = source_files()

    [
      "# Background jobs\n\n## Oban instances\n\n",
      if(instances == [],
        do: "_No Oban config found in application env._\n",
        else: Enum.map(instances, &instance_md/1)
      ),
      "\n## Workers\n\n",
      "| Worker | Queue | Max attempts | Priority | Unique | Enqueued from | Defined in |\n|---|---|---|---|---|---|---|\n",
      Enum.map(workers, fn w ->
        o = w.__opts__()

        row([
          inspect(w),
          o[:queue],
          o[:max_attempts],
          o[:priority],
          if(o[:unique], do: "`#{inspect(o[:unique])}`", else: "no"),
          enqueue_sites(w, sources),
          source(w)
        ])
      end),
      ash_oban_md(ash)
    ]
  end

  defp oban_conf?(conf),
    do:
      Keyword.keyword?(conf) and
        (Keyword.has_key?(conf, :queues) or Keyword.has_key?(conf, :plugins)) and
        Keyword.has_key?(conf, :repo)

  defp instance_md({app, key, conf}) do
    plugins = List.wrap(conf[:plugins])

    crons =
      for p <- plugins,
          {mod, opts} <- [if(is_tuple(p), do: p, else: {p, []})],
          mod |> inspect() |> String.ends_with?("Cron"),
          entry <- List.wrap(opts[:crontab]),
          do: {mod, opts[:timezone], entry}

    [
      "### `#{inspect(key)}` (app `#{app}`)\n\n",
      "- repo: `#{inspect(conf[:repo])}` · engine: `#{inspect(conf[:engine] || Oban.Engines.Basic)}` · notifier: `#{inspect(conf[:notifier] || "default")}` · testing: `#{inspect(conf[:testing])}`\n",
      "- queues: `#{inspect(conf[:queues])}`\n",
      "- plugins: #{plugins |> Enum.map(&"`#{inspect(if is_tuple(&1), do: elem(&1, 0), else: &1)}`") |> Enum.join(", ")}\n",
      if(crons == [],
        do: "- cron: none\n",
        else: [
          "\n| Schedule | Worker | Args / opts | Plugin | Timezone |\n|---|---|---|---|---|\n",
          Enum.map(crons, fn {mod, tz, entry} ->
            {expr, worker, opts} =
              case entry do
                {e, w} -> {e, w, []}
                {e, w, o} -> {e, w, o}
                other -> {inspect(other), "?", []}
              end

            row(["`#{expr}`", inspect(worker), "`#{inspect(opts)}`", short(mod), tz || "Etc/UTC"])
          end)
        ]
      ),
      "\n"
    ]
  end

  defp ash_oban_md(ash) do
    if Code.ensure_loaded?(AshOban.Info) do
      triggers = for r <- ash, t <- AshOban.Info.oban_triggers(r), do: {r, t}

      scheduled =
        for r <- ash, s <- safe(fn -> AshOban.Info.oban_scheduled_actions(r) end, []), do: {r, s}

      [
        "\n## AshOban triggers\n\n",
        "| Resource | Trigger | Action | Scheduler cron | Queue | Max attempts | Where | Worker |\n|---|---|---|---|---|---|---|---|\n",
        Enum.map(triggers, fn {r, t} ->
          row([
            inspect(r),
            t.name,
            t.action,
            "`#{inspect(Map.get(t, :scheduler_cron))}`",
            Map.get(t, :queue),
            Map.get(t, :max_attempts),
            "`#{t |> Map.get(:where) |> inspect() |> String.slice(0, 80)}`",
            inspect(Map.get(t, :worker_module_name))
          ])
        end),
        "\n## AshOban scheduled actions\n\n",
        "| Resource | Name | Action | Cron | Queue | Max attempts | Worker |\n|---|---|---|---|---|---|---|\n",
        Enum.map(scheduled, fn {r, s} ->
          row([
            inspect(r),
            s.name,
            Map.get(s, :action),
            "`#{Map.get(s, :cron)}`",
            Map.get(s, :queue),
            Map.get(s, :max_attempts),
            inspect(Map.get(s, :worker_module_name))
          ])
        end)
      ]
    else
      []
    end
  end

  defp source_files do
    ["lib/**/*.ex", "apps/*/lib/**/*.ex", "config/**/*.exs"]
    |> Enum.flat_map(&Path.wildcard/1)
    |> Map.new(&{&1, File.read!(&1)})
  end

  defp enqueue_sites(worker, sources) do
    full = inspect(worker)
    last = worker |> Module.split() |> List.last()
    own = source(worker)

    sources
    |> Enum.filter(fn {path, body} ->
      path != own and (String.contains?(body, full) or String.contains?(body, last <> ".new("))
    end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
    |> Enum.join("<br>")
  end

  # ---------------------------------------------------------------- routes.md

  defp routes_md(modules) do
    routers = Enum.filter(modules, &function_exported?(&1, :__routes__, 0))

    [
      "# Routes\n",
      Enum.map(routers, fn router ->
        [
          "\n## #{inspect(router)}\n\n",
          "Pipelines `?` = host-scoped route (pipelines not resolvable without the host).\n\n",
          "| Verb | Path | Handler | Action | Pipelines | live_session (on_mount) |\n|---|---|---|---|---|---|\n",
          Enum.map(router.__routes__(), fn r ->
            {handler, action, session} =
              case r.metadata do
                %{phoenix_live_view: {lv, act, _, session}} ->
                  {"live " <> inspect(lv), act, live_session(session)}

                _ ->
                  {inspect(r.plug), r.plug_opts, ""}
              end

            row([r.verb, r.path, handler, inspect(action), pipelines(router, r), session])
          end)
        ]
      end)
    ]
  end

  defp live_session(%{name: name} = session) do
    hooks =
      session
      |> get_in([:extra, :on_mount])
      |> List.wrap()
      |> Enum.map(fn hook -> hook |> Map.get(:id) |> inspect() end)

    "#{name} (#{Enum.join(hooks, ", ")})"
  end

  defp live_session(_), do: ""

  defp pipelines(router, r) do
    case Phoenix.Router.route_info(router, r.verb |> to_string() |> String.upcase(), r.path, nil) do
      %{pipe_through: pipes} -> Enum.join(pipes, ", ")
      _ -> "?"
    end
  rescue
    _ -> "?"
  end

  # ---------------------------------------------------------------- helpers

  defp row(cells),
    do: [
      "| ",
      cells |> Enum.map(&(&1 |> cell() |> String.replace("|", "\\|"))) |> Enum.join(" | "),
      " |\n"
    ]

  defp cell(nil), do: ""
  defp cell(v) when is_binary(v), do: String.replace(v, "\n", " ")
  defp cell(v) when is_atom(v) or is_number(v), do: to_string(v)
  defp cell(v), do: inspect(v)

  defp short(nil), do: ""
  defp short(m) when is_atom(m), do: m |> inspect() |> String.split(".") |> List.last()

  defp namespace(m), do: m |> Module.split() |> Enum.at(1, inspect(m))

  defp source(m) do
    m.module_info(:compile)[:source] |> to_string() |> Path.relative_to_cwd()
  end

  defp safe(fun, default) do
    fun.()
  rescue
    _ -> default
  end
end

ArchIntrospect.main(System.argv())
