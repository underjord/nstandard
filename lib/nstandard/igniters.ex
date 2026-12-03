defmodule Nstandard.Igniters do
  @moduledoc """
  Igniters for adding the standard parts to a mix project.
  """

  alias Igniter.Project.Application, as: ProjectApplication
  alias Igniter.Project.Config, as: ProjectConfig
  alias Igniter.Project.Deps, as: ProjectDeps
  alias Igniter.Project.MixProject
  alias Rewrite.Source

  @deps [
    {:ex_doc, "~> 0.40", only: [:dev, :test], runtime: false},
    {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
    {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
    {:spellweaver, "~> 0.1.8", only: [:dev, :test], runtime: false}
  ]

  # The Mix task each linter dep provides, as the aliases run it.
  @linter_tasks [credo: "credo", spellweaver: "spellweaver.check", dialyxir: "dialyzer"]

  @aliases [
    check: [
      "hex.audit",
      "compile --warnings-as-errors --force",
      "format --check-formatted",
      "credo --strict",
      "deps.unlock --check-unused",
      "spellweaver.check",
      "dialyzer"
    ],
    precommit: [
      "hex.audit",
      "compile --warnings-as-errors --force",
      "format",
      "credo --strict",
      "deps.unlock --unused",
      "spellweaver.check",
      "dialyzer",
      "test"
    ]
  ]

  @apache "Apache-2.0"

  @doc """
  Adds `name`, `description` and `docs` to the project, each only when it
  isn't set.
  """
  def add_docs(igniter) do
    app_name = ProjectApplication.app_name(igniter)

    fancy_name =
      app_name
      |> to_string()
      |> String.replace("_", " ")
      |> String.capitalize()

    igniter
    |> add_project_value(:name, fancy_name)
    |> add_project_value(:description, "TODO: write a proper description")
    |> add_project_keywords(:docs, main: "readme", extras: ["README.md"])
  end

  @doc """
  Adds the `package` metadata Hex needs, each key only when it isn't set.

  `licenses` is only set to Apache-2.0 when that is what the project's license
  file says, or when there is no license file and `add_license/1` will add
  one. A project under another license is told to fill it in.
  """
  def add_package(igniter) do
    app_name = ProjectApplication.app_name(igniter)

    igniter
    |> add_project_keywords(:package, name: app_name)
    |> add_package_licenses()
    |> add_project_keywords(:package,
      links: %{"GitHub" => "https://github.com/TODO/#{app_name}"}
    )
  end

  defp add_package_licenses(igniter) do
    license = license_file(igniter)

    cond do
      mix_value(igniter, :project, [:package, :licenses]) != nil ->
        igniter

      license == nil or apache?(igniter, license) ->
        add_project_keywords(igniter, :package, licenses: [@apache])

      true ->
        Igniter.add_notice(
          igniter,
          "`package` in mix.exs has no `licenses`, which Hex needs to publish. " <>
            "It wasn't set to #{@apache} because #{license} looks like another license. " <>
            "Set it to the SPDX identifier that matches."
        )
    end
  end

  @doc """
  Adds the `check` and `precommit` aliases, the dialyzer config and the linter
  deps.

  What is already in `mix.exs` stays as it is. When that leaves the linters
  unable to run, such as a `check` alias without them or a linter dep that
  isn't available in the environment an alias runs in, a warning says what
  to change.
  """
  def add_linters(igniter) do
    had_precommit? = mix_value(igniter, :project, [:aliases, :precommit]) != nil

    igniter
    |> add_project_keywords(:aliases, @aliases)
    |> warn_about_kept_aliases()
    |> maybe_prefer_test_env(not had_precommit?)
    |> add_project_keywords(:dialyzer,
      plt_add_apps: [:mix],
      ignore_warnings: ".dialyzer_ignore.exs"
    )
    |> add_linter_deps()
  end

  # An alias that was already there is kept. Say which linters it leaves out:
  # as a warning for `check`, which is how the linters are run, and as a
  # notice for `precommit`, which Phoenix projects come with.
  defp warn_about_kept_aliases(igniter) do
    Enum.reduce(@aliases, igniter, fn {name, ours}, igniter ->
      case alias_tasks(igniter, name) do
        {:ok, theirs} ->
          missing = Enum.reject(linter_steps(ours), &(task_name(&1) in theirs))
          warn_about_kept_alias(igniter, name, missing)

        :error ->
          igniter
      end
    end)
  end

  defp warn_about_kept_alias(igniter, _name, []), do: igniter

  defp warn_about_kept_alias(igniter, name, missing) do
    message =
      "mix.exs already has a `#{name}` alias, which was kept as it is. It doesn't run " <>
        "#{code_list(missing)}. Add #{if match?([_], missing), do: "it", else: "them"} " <>
        "to run the linters with `mix #{name}`."

    if name == :check,
      do: Igniter.add_warning(igniter, message),
      else: Igniter.add_notice(igniter, message)
  end

  defp linter_steps(steps) do
    Enum.filter(steps, &(task_name(&1) in Keyword.values(@linter_tasks)))
  end

  # The names of the Mix tasks an alias runs, when it is a literal list.
  defp alias_tasks(igniter, name) do
    case literal(mix_value(igniter, :project, [:aliases, name])) do
      {:ok, steps} when is_list(steps) or is_binary(steps) ->
        {:ok, for(step <- List.wrap(steps), is_binary(step), do: task_name(step))}

      _ ->
        :error
    end
  end

  defp task_name(step), do: step |> String.split() |> List.first()

  # `precommit` runs the tests, so it runs in the test environment. Only for
  # the alias added here: one that was already there keeps running where it did.
  defp maybe_prefer_test_env(igniter, false), do: igniter

  defp maybe_prefer_test_env(igniter, true) do
    update_mix(
      igniter,
      :cli,
      [:preferred_envs, :precommit],
      fn
        nil -> {:ok, {:code, :test}}
        zipper -> {:ok, zipper}
      end,
      "Couldn't set the environment of `mix precommit` in mix.exs. Add " <>
        "`preferred_envs: [precommit: :test]` to `cli/0`, since it runs the tests."
    )
  end

  defp add_linter_deps(igniter) do
    Enum.reduce(@deps, igniter, fn {name, _requirement, _opts} = dep, igniter ->
      case ProjectDeps.get_dep(igniter, name) do
        {:ok, nil} ->
          add_dep(igniter, dep)

        {:ok, declaration} ->
          warn_unless_dep_available(igniter, name, declaration)

        _ ->
          Igniter.add_warning(igniter, dep_not_added(dep))
      end
    end)
  end

  defp add_dep(igniter, dep) do
    added = ProjectDeps.add_dep(igniter, dep, append?: true)

    if length(added.issues) > length(igniter.issues) or
         length(added.warnings) > length(igniter.warnings) do
      Igniter.add_warning(igniter, dep_not_added(dep))
    else
      added
    end
  end

  defp dep_not_added({name, _requirement, _opts} = dep) do
    use =
      case @linter_tasks[name] do
        nil -> "`mix docs` needs it"
        task -> "`mix check` needs it for `#{task}`"
      end

    "Couldn't add #{name} to the deps in mix.exs, and #{use}. Add it yourself: `#{inspect(dep)}`"
  end

  # A dep that was already there is kept as it is, whatever its version or
  # source. The aliases still need it in the environments they run in.
  defp warn_unless_dep_available(igniter, name, declaration) do
    with task when task != nil <- @linter_tasks[name],
         {:ok, only} when only != nil <- dep_only(declaration) do
      Enum.reduce(Keyword.keys(@aliases), igniter, fn alias_name, igniter ->
        warn_unless_dep_in_env(igniter, {name, only}, alias_name, task)
      end)
    else
      _ -> igniter
    end
  end

  defp warn_unless_dep_in_env(igniter, {name, only}, alias_name, task) do
    env = alias_env(igniter, alias_name)

    if env not in only and alias_runs?(igniter, alias_name, task) do
      Igniter.add_warning(
        igniter,
        "#{name} is already in the deps in mix.exs with `only: #{inspect(only)}`, " <>
          "which was kept. `mix #{alias_name}` runs `#{task}` in :#{env}, so add " <>
          ":#{env} to its `only`."
      )
    else
      igniter
    end
  end

  defp dep_only(declaration) do
    with {:ok, quoted} <- Code.string_to_quoted(declaration),
         {:ok, dep} <- literal(quoted) do
      opts =
        case dep do
          {_name, opts} when is_list(opts) -> opts
          {_name, _requirement, opts} when is_list(opts) -> opts
          _ -> []
        end

      {:ok, opts |> Keyword.get(:only) |> then(&(&1 && List.wrap(&1)))}
    end
  end

  defp alias_env(igniter, alias_name) do
    case literal(mix_value(igniter, :cli, [:preferred_envs, alias_name])) do
      {:ok, env} when is_atom(env) and env != nil -> env
      _ -> :dev
    end
  end

  defp alias_runs?(igniter, alias_name, task) do
    case alias_tasks(igniter, alias_name) do
      {:ok, tasks} -> task in tasks
      :error -> false
    end
  end

  defp code_list(items), do: Enum.map_join(items, ", ", &"`#{&1}`")

  @doc """
  Adds `.credo.exs`. An existing one is kept, with a warning that credo runs
  with those checks.
  """
  def add_credo_config(igniter) do
    contents = """
    %{
      configs: [
        %{
          name: "default",
          files: %{
            included: ["lib/"],
          },
          strict: true,
          checks: [
            {Credo.Check.Refactor.MapInto, false},
            {Credo.Check.Warning.LazyLogging, false},
            {Credo.Check.Readability.LargeNumbers, only_greater_than: 86400},
            {Credo.Check.Readability.ParenthesesOnZeroArityDefs, parens: true},
            {Credo.Check.Readability.Specs, tags: []},
            {Credo.Check.Readability.StrictModuleLayout, tags: []},
            # common source of CVEs:
            # https://erlef.org/blog/eef/atom-exhaustion
            {Credo.Check.Warning.UnsafeToAtom, []}
          ]
        }
      ]
    }
    """

    # Compared as Igniter would format it, so that the file this added on an
    # earlier run counts as the same.
    contents = Code.format_string!(contents) |> IO.iodata_to_binary() |> Kernel.<>("\n")

    create_file(igniter, ".credo.exs", contents,
      warning:
        ".credo.exs already exists and was kept as it is, so `mix credo` runs with your " <>
          "checks and not the ones nstandard sets up."
    )
  end

  @doc """
  Adds the Apache-2.0 license text as `LICENSE.md`, unless the project has a
  license already.

  Any license counts: `LICENSE`, `LICENCE`, `COPYING` or `UNLICENSE` with
  whatever extension or suffix, or a REUSE `LICENSES` directory. So does
  `licenses` in `mix.exs` naming something other than Apache-2.0.
  """
  def add_license(igniter) do
    declared = literal(mix_value(igniter, :project, [:package, :licenses]))

    cond do
      license_file(igniter) != nil ->
        igniter

      match?({:ok, _}, declared) and @apache not in List.wrap(elem(declared, 1)) ->
        {:ok, licenses} = declared

        Igniter.add_notice(
          igniter,
          "No license file was added: mix.exs says the license is #{inspect(licenses)} " <>
            "and nstandard only has the text of #{@apache}. Add a LICENSE file with its text."
        )

      true ->
        license =
          :code.priv_dir(:nstandard)
          |> Path.join("LICENSE.md")
          |> File.read!()

        Igniter.create_new_file(igniter, "LICENSE.md", license)
    end
  end

  # The project's license file or REUSE directory, if it has one.
  defp license_file(igniter) do
    igniter
    |> entries(".")
    |> Enum.sort()
    |> Enum.find(&(&1 =~ ~r/^(licen[sc]es?|copying|unlicen[sc]e)([-_.].*)?$/i))
  end

  defp apache?(igniter, license) do
    case entries(igniter, license) do
      [] ->
        content = file_content(igniter, license)
        content =~ "Apache License" and content =~ ~r/Version 2\.0/

      # A REUSE directory, with a file per license named by its SPDX identifier.
      files ->
        Enum.any?(files, &(Path.rootname(&1) == @apache))
    end
  end

  @doc """
  Adds `CHANGELOG.md`, unless the project keeps a changelog already, under
  that or a similar name.
  """
  def add_changelog(igniter) do
    changelog = """
    # Changelog

    ## v0.1.0

    - TODO: write changelog
    """

    if Enum.any?(entries(igniter, "."), &(&1 =~ ~r/^(changelog|changes|history|news)(\.|$)/i)) do
      igniter
    else
      Igniter.create_new_file(igniter, "CHANGELOG.md", changelog)
    end
  end

  @doc """
  Adds an empty `.dialyzer_ignore.exs`, unless there is one or `mix.exs`
  points dialyzer at another ignore file.
  """
  def add_dialyzer_ignore(igniter) do
    path = ".dialyzer_ignore.exs"

    dialyzer_ignore =
      :code.priv_dir(:nstandard)
      |> Path.join(path)
      |> File.read!()

    case literal(mix_value(igniter, :project, [:dialyzer, :ignore_warnings])) do
      {:ok, other} when other != path -> igniter
      _ -> create_file(igniter, path, dialyzer_ignore)
    end
  end

  @doc """
  Pins the Bun version that spellweaver runs cspell with, when the project
  has a `config/config.exs` and doesn't set one.
  """
  def add_bun_config(igniter) do
    if Igniter.exists?(igniter, "config/config.exs") do
      ProjectConfig.configure_new(
        igniter,
        "config/config.exs",
        :bun,
        [:version],
        "1.2.2"
      )
    else
      igniter
    end
  end

  @doc """
  Adds `.cspell.json`, unless the project has a cspell config already, under
  any of the names and places cspell looks for one.
  """
  def add_cspell_config(igniter) do
    contents = """
    {
      "$schema": "https://raw.githubusercontent.com/streetsidesoftware/cspell/main/cspell.schema.json",
      "version": "0.2",
      "language": "en",
      "useGitignore": true,
      "dictionaryDefinitions": [
        {
          "name": "fhunleth-cspell-dictionary",
          "path": "https://raw.githubusercontent.com/fhunleth/fhunleth-cspell-dictionary/refs/heads/main/words.txt",
          "addWords": false
        }
      ],
      "dictionaries": [
        "elixir",
        "en-gb",
        "fhunleth-cspell-dictionary"
      ],
      "ignorePaths": [
        "deps",
        "_build",
        "assets",
        "mix.exs",
        "priv",
        "test"
      ],
      "words": []
    }
    """

    if cspell_config?(igniter) do
      igniter
    else
      Igniter.create_new_file(igniter, ".cspell.json", contents)
    end
  end

  # cspell reads the first of these it finds, so a second config would replace
  # the project's own. https://cspell.org/docs/Configuration
  defp cspell_config?(igniter) do
    config? = fn dir ->
      Enum.any?(
        entries(igniter, dir),
        &(&1 =~ ~r/^\.?cspell(\.config)?\.(jsonc?|ya?ml|toml|[cm]?[jt]s)$/i)
      )
    end

    Enum.any?([".", ".config", ".vscode"], config?) or
      (Igniter.exists?(igniter, "package.json") and
         file_content(igniter, "package.json") =~ ~s("cspell"))
  end

  @doc """
  Adds `.github/dependabot.yml`, which updates Hex deps and the actions the
  workflows use. An existing config is kept.
  """
  def add_dependabot(igniter) do
    dependabot =
      :code.priv_dir(:nstandard)
      |> Path.join("github/dependabot.yml")
      |> File.read!()

    case Enum.find(
           ["dependabot.yml", "dependabot.yaml"],
           &Igniter.exists?(igniter, ".github/#{&1}")
         ) do
      nil ->
        Igniter.create_new_file(igniter, ".github/dependabot.yml", dependabot)

      name ->
        if file_content(igniter, ".github/#{name}") =~ "github-actions" do
          igniter
        else
          Igniter.add_notice(
            igniter,
            ".github/#{name} already exists and was kept as it is. It doesn't update " <>
              "`github-actions`, which the workflows rely on to keep their pinned actions current."
          )
        end
    end
  end

  @doc """
  Lints and tests on pushes and pull requests. Leaves an existing `ci.yml`
  as it is, since the other workflows add it too.
  """
  def add_ci(igniter), do: add_workflow(igniter, "ci.yml", :skip)

  @doc """
  Runs CI weekly, plus a job on the upcoming Elixir and Erlang/OTP versions.
  Needs `add_ci/1`.
  """
  def add_weekly_ci_workflow(igniter) do
    igniter
    |> add_workflow("weekly.yml")
    |> warn_unless_ci_reusable()
  end

  @doc """
  Publishes to Hex and creates a GitHub release when a version tag is pushed.
  Needs `add_ci/1`.
  """
  def add_release_workflow(igniter) do
    igniter
    |> add_workflow("release.yml")
    |> warn_unless_ci_reusable()
  end

  @doc """
  Weekly rebuild and republish of the docs of tagged releases on Hex when a
  newer ExDoc is out.
  """
  def add_docs_workflow(igniter), do: add_workflow(igniter, "docs.yml")

  defp add_workflow(igniter, name, on_exists \\ :warning) do
    path = ".github/workflows/#{name}"
    # GitHub reads both extensions.
    existing = Enum.find([path, Path.rootname(path) <> ".yaml"], &Igniter.exists?(igniter, &1))

    contents =
      :code.priv_dir(:nstandard)
      |> Path.join("github/workflows/#{name}.eex")
      |> EEx.eval_file(assigns: workflow_beam_versions())

    cond do
      existing == nil ->
        Igniter.create_new_file(igniter, path, contents)

      on_exists == :skip or file_content(igniter, existing) == contents ->
        igniter

      true ->
        Igniter.add_warning(
          igniter,
          "#{existing} already exists and was kept as it is, so nstandard's #{name} wasn't added."
        )
    end
  end

  # weekly.yml and release.yml run ci.yml as a reusable workflow. A CI workflow
  # that was already there is kept as it is and may not allow that.
  defp warn_unless_ci_reusable(igniter) do
    path = ".github/workflows/ci.yml"

    warning =
      cond do
        not Igniter.exists?(igniter, path) ->
          "#{path} doesn't exist, and weekly.yml and release.yml run it. " <>
            "Point their `uses:` at your CI workflow."

        not String.contains?(file_content(igniter, path), "workflow_call") ->
          "#{path} has no `workflow_call` trigger, which weekly.yml and release.yml " <>
            "need to run it. Add `workflow_call:` under `on:`."

        true ->
          nil
      end

    if warning && warning not in igniter.warnings do
      Igniter.add_warning(igniter, warning)
    else
      igniter
    end
  end

  defp file_content(igniter, path) do
    igniter
    |> Igniter.include_existing_file(path)
    |> Map.fetch!(:rewrite)
    |> Rewrite.source!(path)
    |> Source.get(:content)
  end

  # Workflows run on the Elixir and Erlang/OTP minor versions that the project
  # is set up with, taking their latest patch releases.
  defp workflow_beam_versions do
    %Version{major: major, minor: minor} = Version.parse!(System.version())
    [elixir: "#{major}.#{minor}", otp: System.otp_release()]
  end

  # Creates the file unless it exists. An existing file is never replaced:
  # Igniter's own `on_exists` still replaces a file that is on disk. With
  # `warning:`, keeping a file that differs from `contents` adds that warning.
  defp create_file(igniter, path, contents, opts \\ []) do
    cond do
      not Igniter.exists?(igniter, path) -> Igniter.create_new_file(igniter, path, contents)
      opts[:warning] == nil or file_content(igniter, path) == contents -> igniter
      true -> Igniter.add_warning(igniter, opts[:warning])
    end
  end

  # The names of the files and directories in `dir`, on disk and as the
  # igniter is about to change them.
  defp entries(igniter, dir) do
    on_disk =
      if igniter.assigns[:test_mode?] do
        igniter.assigns[:test_files] |> Map.keys() |> children(dir)
      else
        case File.ls(dir) do
          {:ok, names} -> names
          {:error, _} -> []
        end
      end

    pending = igniter.rewrite |> Rewrite.sources() |> Enum.map(& &1.path) |> children(dir)

    (on_disk ++ pending)
    |> Enum.uniq()
    |> Enum.filter(&Igniter.exists?(igniter, Path.join(dir, &1)))
  end

  defp children(paths, dir) do
    prefix = if dir == ".", do: [], else: Path.split(dir)

    for path <- paths,
        segments = Path.split(path),
        List.starts_with?(segments, prefix),
        child = Enum.at(segments, length(prefix)),
        do: child
  end

  # Adds `name: value` to the project, unless `name` is set.
  defp add_project_value(igniter, name, value) do
    update_mix(
      igniter,
      :project,
      [name],
      keep_or_set({:__block__, [], [value]}),
      "Couldn't add `#{name}` to the project in mix.exs. Add it yourself: " <>
        "`#{name}: #{inspect(value)}`"
    )
  end

  # Adds the pairs to the project's `name` keyword list, such as `aliases`,
  # each unless its key is set. The list may be inline in `project/0` or come
  # from a function, public or private. Without one, adds `name: name()` and
  # the function.
  defp add_project_keywords(igniter, name, kv_pairs) do
    igniter =
      update_mix(
        igniter,
        :project,
        [name],
        keep_or_set({name, [], []}),
        "Couldn't add `#{name}` to the project in mix.exs."
      )

    # Igniter follows `name()` to the function when there is one. Left on the
    # call, the function is still to be made, which only its own path does.
    {function, base} =
      case mix_value(igniter, :project, [name]) do
        {^name, _, []} -> {name, []}
        _ -> {:project, [name]}
      end

    Enum.reduce(kv_pairs, igniter, fn {key, value}, igniter ->
      update_mix(
        igniter,
        function,
        base ++ [key],
        keep_or_set({:__block__, [], [value]}),
        "Couldn't add `#{key}` to `#{name}` in mix.exs. Add it yourself: " <>
          "`#{key}: #{inspect(value)}`"
      )
    end)
  end

  defp keep_or_set(quoted) do
    fn
      nil -> {:ok, {:code, quoted}}
      zipper -> {:ok, zipper}
    end
  end

  # `MixProject.update/4` adds an issue when it can't find its way in a
  # `mix.exs` that is out of the ordinary, and an issue stops the whole
  # installer. Skip that one change and say what to add by hand instead.
  defp update_mix(igniter, function_name, path, updater, warning) do
    updated = MixProject.update(igniter, function_name, path, updater)

    if mix_issues(updated) > mix_issues(igniter) do
      Igniter.add_warning(igniter, warning)
    else
      updated
    end
  end

  # Igniter puts the issues of a file on its source.
  defp mix_issues(igniter) do
    case Rewrite.source(igniter.rewrite, "mix.exs") do
      {:ok, source} -> length(Source.issues(source)) + length(igniter.issues)
      {:error, _} -> length(igniter.issues)
    end
  end

  # The code at `path` in `mix.exs` as it is now, or nil when nothing is set.
  defp mix_value(igniter, function_name, path) do
    key = {__MODULE__, make_ref()}

    # The result is thrown away: looking makes `MixProject.update/4` add the
    # keys on the way.
    MixProject.update(igniter, function_name, path, fn zipper ->
      Process.put(key, zipper && zipper.node)
      {:warning, :read_only}
    end)

    Process.delete(key)
  end

  # The value of code that is a literal, such as `["MIT"]` or `:test`.
  defp literal(nil), do: :error

  defp literal(quoted) do
    with {:ok, quoted} <- quoted |> Sourceror.to_string() |> Code.string_to_quoted(),
         true <- Macro.quoted_literal?(quoted) do
      {value, _binding} = Code.eval_quoted(quoted)
      {:ok, value}
    else
      _ -> :error
    end
  end
end
