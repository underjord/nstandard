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

  def add_docs(igniter) do
    app_name = ProjectApplication.app_name(igniter)

    fancy_name =
      app_name
      |> to_string()
      |> String.replace("_", " ")
      |> String.capitalize()

    igniter
    |> new_project_string([:name], fancy_name)
    |> new_project_string(
      [:description],
      "TODO: write a proper description"
    )
    |> new_project_function(:docs, main: "readme", extras: ["README.md"])
  end

  def add_package(igniter) do
    app_name = ProjectApplication.app_name(igniter)

    igniter
    |> new_project_function(:package,
      name: app_name,
      licenses: ["Apache-2.0"],
      links: %{"GitHub" => "https://github.com/TODO/#{app_name}"}
    )
  end

  def add_linters(igniter) do
    igniter =
      igniter
      |> new_project_function(:aliases,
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
      )
      |> MixProject.update(
        :cli,
        [:preferred_envs, :precommit],
        fn _ -> {:ok, {:code, :test}} end
      )
      |> new_project_function(:dialyzer,
        plt_add_apps: [:mix],
        ignore_warnings: ".dialyzer_ignore.exs"
      )

    # Igniter asks before replacing a dep that is already there, even with `--yes`.
    yes? = !!igniter.args.options[:yes]

    @deps
    |> Enum.reduce(igniter, fn dep, igniter ->
      ProjectDeps.add_dep(igniter, dep, append?: true, yes?: yes?)
    end)
  end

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

    igniter
    |> create_file(".credo.exs", contents)
  end

  def add_license(igniter) do
    license =
      :code.priv_dir(:nstandard)
      |> Path.join("LICENSE.md")
      |> File.read!()

    igniter
    |> create_file("LICENSE.md", license)
  end

  def add_changelog(igniter) do
    changelog = """
    # Changelog

    ## v0.1.0

    - TODO: write changelog
    """

    igniter
    |> create_file("CHANGELOG.md", changelog)
  end

  def add_dialyzer_ignore(igniter) do
    dialyzer_ignore =
      :code.priv_dir(:nstandard)
      |> Path.join(".dialyzer_ignore.exs")
      |> File.read!()

    igniter
    |> create_file(".dialyzer_ignore.exs", dialyzer_ignore)
  end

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

    igniter
    |> create_file(".cspell.json", contents)
  end

  def add_dependabot(igniter) do
    dependabot =
      :code.priv_dir(:nstandard)
      |> Path.join("github/dependabot.yml")
      |> File.read!()

    igniter
    |> create_file(".github/dependabot.yml", dependabot)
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
    contents =
      :code.priv_dir(:nstandard)
      |> Path.join("github/workflows/#{name}.eex")
      |> EEx.eval_file(assigns: workflow_beam_versions())

    create_file(igniter, ".github/workflows/#{name}", contents, on_exists)
  end

  # weekly.yml and release.yml run ci.yml as a reusable workflow. A ci.yml that
  # was already there is kept as it is and may not allow that.
  defp warn_unless_ci_reusable(igniter) do
    path = ".github/workflows/ci.yml"

    warning =
      "#{path} has no `workflow_call` trigger, which weekly.yml and release.yml " <>
        "need to run it. Add `workflow_call:` under `on:`."

    if Igniter.exists?(igniter, path) and warning not in igniter.warnings and
         not String.contains?(file_content(igniter, path), "workflow_call") do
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

  # Creates the file unless it exists, then warns (`:warning`) or does nothing
  # (`:skip`). Igniter's own `on_exists` still replaces a file that is on disk.
  defp create_file(igniter, path, contents, on_exists \\ :warning) do
    cond do
      not Igniter.exists?(igniter, path) -> Igniter.create_new_file(igniter, path, contents)
      on_exists == :warning -> Igniter.add_warning(igniter, "#{path}: File already exists")
      on_exists == :skip -> igniter
    end
  end

  defp new_project_function(igniter, function_name, kv_pairs) do
    igniter
    |> MixProject.update(:project, [function_name], fn zipper ->
      if zipper do
        {:ok, zipper}
      else
        {:ok,
         {:code,
          quote do
            unquote(function_name)()
          end}}
      end
    end)
    |> add_kv_pairs(function_name, kv_pairs)
  end

  defp add_kv_pairs(igniter, function_name, kv_pairs) do
    # Check if the function exists as defp in mix.exs (e.g., Phoenix projects).
    # If so, route through :project which resolves both def and defp.
    # Otherwise, use the direct function path which creates the function if needed.
    use_project_path = has_defp_in_mix?(igniter, function_name)

    kv_pairs
    |> Enum.reduce(igniter, fn {key, value}, igniter ->
      updater = fn
        nil ->
          {:ok, {:code, {:__block__, [], [value]}}}

        zipper ->
          {:ok, zipper}
      end

      if use_project_path do
        MixProject.update(igniter, :project, [function_name, key], updater)
      else
        MixProject.update(igniter, function_name, [key], updater)
      end
    end)
  end

  defp has_defp_in_mix?(igniter, function_name) do
    case Rewrite.source(igniter.rewrite, "mix.exs") do
      {:ok, source} ->
        source
        |> Source.get(:content)
        |> String.contains?("defp #{function_name}")

      _ ->
        false
    end
  end

  defp new_project_string(igniter, path, value) do
    igniter
    |> MixProject.update(:project, path, fn zipper ->
      if zipper do
        {:ok, zipper}
      else
        {:ok, {:code, {:__block__, [], [value]}}}
      end
    end)
  end
end
