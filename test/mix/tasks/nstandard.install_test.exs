defmodule Mix.Tasks.Nstandard.InstallTest do
  use ExUnit.Case, async: true
  import Igniter.Test

  test "project is set up according to the nerves standard practices" do
    test_project()
    |> Igniter.compose_task("nstandard.install", ["--yes"])
    # Verify files are created
    |> assert_creates(".credo.exs")
    |> assert_creates(".cspell.json")
    |> assert_creates(".dialyzer_ignore.exs")
    |> assert_creates("LICENSE.md")
    |> assert_creates("CHANGELOG.md")
    # Verify dependencies are added to mix.exs
    |> assert_has_patch(
      "mix.exs",
      """
       + |      {:ex_doc, \"~> 0.40\", only: [:dev, :test], runtime: false},
       + |      {:dialyxir, \"~> 1.4\", only: [:dev, :test], runtime: false},
       + |      {:credo, \"~> 1.7\", only: [:dev, :test], runtime: false},
       + |      {:spellweaver, \"~> 0.1.8\", only: [:dev, :test], runtime: false}
      """
    )
    # Verify check alias is added
    |> assert_has_patch(
      "mix.exs",
      """
      + |      check: [
      + |        \"hex.audit\",
      + |        \"compile --warnings-as-errors --force\",
      + |        \"format --check-formatted\",
      + |        \"credo --strict\",
      + |        \"deps.unlock --check-unused\",
      + |        \"spellweaver.check\",
      + |        \"dialyzer\"
      + |      ]
      """
    )
    # Verify precommit alias is added
    |> assert_has_patch(
      "mix.exs",
      """
      + |      precommit: [
      + |        \"hex.audit\",
      + |        \"compile --warnings-as-errors --force\",
      + |        \"format\",
      + |        \"credo --strict\",
      + |        \"deps.unlock --unused\",
      + |        \"spellweaver.check\",
      + |        \"dialyzer\",
      + |        \"test\"
      + |      ]
      """
    )
    # Verify cli function is added with preferred_envs
    |> assert_has_patch("mix.exs", " + |      preferred_envs: [precommit: :test]")
    # Verify dialyzer configuration is added
    |> assert_has_patch("mix.exs", " + |      plt_add_apps: [:mix],")
    |> assert_has_patch("mix.exs", " + |      ignore_warnings: \".dialyzer_ignore.exs\"")
  end

  test "adds proper credo configuration" do
    test_project()
    |> Igniter.compose_task("nstandard.install", ["--yes"])
    |> assert_has_patch(
      ".credo.exs",
      """
      1  |%{
      2  |  configs: [
      3  |    %{
      4  |      name: "default",
      5  |      files: %{
      6  |        included: ["lib/"]
      7  |      },
      8  |      strict: true,
      9  |      checks: [
      10 |        {Credo.Check.Refactor.MapInto, false},
      11 |        {Credo.Check.Warning.LazyLogging, false},
      12 |        {Credo.Check.Readability.LargeNumbers, only_greater_than: 86400},
      13 |        {Credo.Check.Readability.ParenthesesOnZeroArityDefs, parens: true},
      14 |        {Credo.Check.Readability.Specs, tags: []},
      15 |        {Credo.Check.Readability.StrictModuleLayout, tags: []},
      16 |        # common source of CVEs:
      17 |        # https://erlef.org/blog/eef/atom-exhaustion
      18 |        {Credo.Check.Warning.UnsafeToAtom, []}
      19 |      ]
      20 |    }
      21 |  ]
      22 |}
      23 |
      """
    )
  end

  test "adds package configuration with proper links and license" do
    test_project()
    |> Igniter.compose_task("nstandard.install", ["--yes"])
    |> assert_has_patch("mix.exs", " + |      package: package(),")
    |> assert_has_patch("mix.exs", " + |      licenses: [\"Apache-2.0\"],")
    |> assert_has_patch(
      "mix.exs",
      " + |      links: %{\"GitHub\" => \"https://github.com/TODO/test\"}"
    )
  end

  test "adds docs configuration" do
    test_project()
    |> Igniter.compose_task("nstandard.install", ["--yes"])
    |> assert_has_patch("mix.exs", " + |      docs: docs(),")
    |> assert_has_patch("mix.exs", " + |      main: \"readme\",")
    |> assert_has_patch("mix.exs", " + |      extras: [\"README.md\"]")
  end

  test "works with existing aliases function (Phoenix-style project)" do
    phx_mix_exs = """
    defmodule Test.MixProject do
      use Mix.Project

      def project do
        [
          app: :test,
          version: "0.1.0",
          elixir: "~> 1.17",
          start_permanent: Mix.env() == :prod,
          aliases: aliases(),
          deps: deps()
        ]
      end

      def cli do
        [
          preferred_envs: [precommit: :test]
        ]
      end

      def application do
        [
          extra_applications: [:logger]
        ]
      end

      defp aliases do
        [
          setup: ["deps.get", "ecto.setup"],
          precommit: ["compile --warnings-as-errors", "deps.unlock --unused", "format", "test"]
        ]
      end

      defp deps do
        [
          # {:dep_from_hexpm, "~> 0.3.0"},
        ]
      end
    end
    """

    diff =
      test_project(files: %{"mix.exs" => phx_mix_exs})
      |> Igniter.compose_task("nstandard.install", ["--yes"])
      |> Igniter.Test.diff(only: "mix.exs")

    # Should add check alias into the existing defp aliases function
    assert diff =~ "check: ["
    # Should NOT create a duplicate def aliases function
    refute diff =~ "+ |  def aliases do"
  end

  @workflows ".github/workflows/"

  test "--yes adds all GitHub workflows, on the current Elixir and OTP versions" do
    %Version{major: major, minor: minor} = Version.parse!(System.version())
    elixir = "#{major}.#{minor}"
    otp = System.otp_release()

    igniter =
      test_project()
      |> Igniter.compose_task("nstandard.install", ["--yes"])
      |> assert_creates(".github/dependabot.yml")

    for workflow <- ["ci.yml", "weekly.yml", "release.yml", "docs.yml"] do
      assert_creates(igniter, @workflows <> workflow)

      content =
        igniter.rewrite
        |> Rewrite.source!(@workflows <> workflow)
        |> Rewrite.Source.get(:content)

      refute content =~ "<%", "#{workflow} has unrendered EEx"

      # Third-party actions are pinned to a commit SHA, with the version in a
      # comment for Dependabot to update.
      for [line] <- Regex.scan(~r/uses: \S+.*/, content),
          not String.starts_with?(line, "uses: ./") do
        assert line =~ ~r/@[0-9a-f]{40} # v\d/, "#{workflow}: action not pinned: #{line}"
      end

      if workflow != "weekly.yml" do
        assert content =~ ~s(elixir: "#{elixir}") or content =~ ~s(elixir-version: "#{elixir}")
        assert content =~ ~s(otp: "#{otp}") or content =~ ~s(otp-version: "#{otp}")
      end
    end
  end

  test "declining weekly CI and Hex release adds only CI, without asking about docs" do
    test_project()
    |> Igniter.compose_task("nstandard.install", ["--no-weekly-ci", "--no-hex-release"])
    |> assert_creates(".github/dependabot.yml")
    |> assert_creates(@workflows <> "ci.yml")
    |> refute_creates(@workflows <> "weekly.yml")
    |> refute_creates(@workflows <> "release.yml")
    |> refute_creates(@workflows <> "docs.yml")
  end

  test "Hex release without docs refresh" do
    test_project()
    |> Igniter.compose_task("nstandard.install", [
      "--weekly-ci",
      "--hex-release",
      "--no-docs-refresh"
    ])
    |> assert_creates(@workflows <> "weekly.yml")
    |> assert_creates(@workflows <> "release.yml")
    |> refute_creates(@workflows <> "docs.yml")
  end

  describe "without options" do
    setup do
      Mix.shell(Mix.Shell.Process)
      on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    end

    test "asks about docs refresh after yes to Hex release" do
      for answer <- ["n", "y", "y"], do: send(self(), {:mix_shell_input, :prompt, answer})

      test_project()
      |> Igniter.compose_task("nstandard.install", [])
      |> refute_creates(@workflows <> "weekly.yml")
      |> assert_creates(@workflows <> "release.yml")
      |> assert_creates(@workflows <> "docs.yml")

      assert_received {:mix_shell, :prompt, ["Run CI weekly" <> _]}
      assert_received {:mix_shell, :prompt, ["Publish to Hex" <> _]}
      assert_received {:mix_shell, :prompt, ["Rebuild and republish the docs" <> _]}
    end

    test "doesn't ask about docs refresh after no to Hex release" do
      for answer <- ["y", "n"], do: send(self(), {:mix_shell_input, :prompt, answer})

      test_project()
      |> Igniter.compose_task("nstandard.install", [])
      |> assert_creates(@workflows <> "weekly.yml")
      |> refute_creates(@workflows <> "release.yml")
      |> refute_creates(@workflows <> "docs.yml")

      assert_received {:mix_shell, :prompt, ["Run CI weekly" <> _]}
      assert_received {:mix_shell, :prompt, ["Publish to Hex" <> _]}
      refute_received {:mix_shell, :prompt, _}
    end
  end

  test "docs refresh is skipped with a warning without Hex release" do
    test_project()
    |> Igniter.compose_task("nstandard.install", [
      "--no-weekly-ci",
      "--no-hex-release",
      "--docs-refresh"
    ])
    |> refute_creates(@workflows <> "docs.yml")
    |> assert_has_warning("Skipped --docs-refresh, it needs --hex-release.")
  end

  test "creates changelog with initial structure" do
    test_project()
    |> Igniter.compose_task("nstandard.install", ["--yes"])
    |> assert_has_patch("CHANGELOG.md", """
    1 |# Changelog
    2 |
    3 |## v0.1.0
    4 |
    5 |- TODO: write changelog
    6 |
    """)
  end

  describe "a project that is already set up" do
    test "running it a second time changes nothing and has nothing to say" do
      igniter =
        test_project()
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> apply_igniter!()
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> assert_unchanged()

      assert igniter.warnings == []
      assert igniter.notices == []
    end

    test "keeps files that differ from nstandard's, with a warning for the ones it was asked for" do
      igniter =
        test_project(
          files: %{
            ".credo.exs" => "%{configs: []}\n",
            ".dialyzer_ignore.exs" => "[~r/my_own/]\n",
            "CHANGELOG.md" => "# My changes\n",
            ".github/dependabot.yml" => "version: 2\nupdates: []\n",
            ".github/workflows/release.yml" => "name: My own release\n"
          }
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> assert_unchanged([
          ".credo.exs",
          ".dialyzer_ignore.exs",
          "CHANGELOG.md",
          ".github/dependabot.yml",
          ".github/workflows/release.yml"
        ])

      assert Enum.sort(igniter.warnings) == [
               ".credo.exs already exists and was kept as it is, so `mix credo` runs with " <>
                 "your checks and not the ones nstandard sets up.",
               ".github/workflows/release.yml already exists and was kept as it is, so " <>
                 "nstandard's release.yml wasn't added."
             ]

      assert [dependabot] = igniter.notices
      assert dependabot =~ ".github/dependabot.yml already exists"
      assert dependabot =~ "github-actions"
    end

    for changelog <- ["CHANGELOG", "changelog.md", "CHANGES.md", "HISTORY.md", "NEWS"] do
      test "doesn't add a changelog next to #{changelog}" do
        test_project(files: %{unquote(changelog) => "Things happened.\n"})
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> refute_creates("CHANGELOG.md")
      end
    end

    test "leaves the dialyzer ignore file to the one mix.exs names" do
      igniter =
        test_project(
          files: %{
            "mix.exs" => mix_exs(project: ~s(dialyzer: [ignore_warnings: "dialyzer.ignore"]))
          }
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> refute_creates(".dialyzer_ignore.exs")

      assert diff(igniter, only: "mix.exs") =~
               ~s(dialyzer: [ignore_warnings: "dialyzer.ignore", plt_add_apps: [:mix]])
    end

    test "a workflow with the .yaml extension counts as that workflow" do
      igniter =
        test_project(
          files: %{
            (@workflows <> "ci.yaml") => "name: My own CI\non:\n  workflow_call:\n",
            (@workflows <> "docs.yaml") => "name: My own docs\n"
          }
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> refute_creates(@workflows <> "ci.yml")
        |> refute_creates(@workflows <> "docs.yml")
        |> assert_creates(@workflows <> "weekly.yml")

      assert Enum.sort(igniter.warnings) == [
               ".github/workflows/ci.yml doesn't exist, and weekly.yml and release.yml run it. " <>
                 "Point their `uses:` at your CI workflow.",
               ".github/workflows/docs.yaml already exists and was kept as it is, so " <>
                 "nstandard's docs.yml wasn't added."
             ]
    end
  end

  describe "license" do
    @mit "MIT License\n\nPermission is hereby granted, free of charge, to any person...\n"
    @apache File.read!("priv/LICENSE.md")

    for name <-
          ~w(LICENSE LICENSE.md LICENSE.txt LICENCE license.md COPYING UNLICENSE LICENSE-MIT) do
      test "an existing #{name} is kept, and nothing is said to be Apache-2.0" do
        igniter =
          test_project(files: %{unquote(name) => @mit})
          |> Igniter.compose_task("nstandard.install", ["--yes"])
          |> assert_unchanged(unquote(name))

        if unquote(name) != "LICENSE.md", do: refute_creates(igniter, "LICENSE.md")

        refute diff(igniter, only: "mix.exs") =~ "licenses"
        assert igniter.warnings == []

        assert [notice] = igniter.notices
        assert notice =~ "`package` in mix.exs has no `licenses`"
        assert notice =~ unquote(name)
      end
    end

    test "an existing Apache-2.0 license under another name is kept and declared" do
      igniter =
        test_project(files: %{"LICENSE" => @apache})
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> assert_unchanged("LICENSE")
        |> refute_creates("LICENSE.md")
        |> assert_has_patch("mix.exs", ~s( + |      licenses: ["Apache-2.0"],))

      assert igniter.notices == []
    end

    test "a REUSE LICENSES directory counts as the license" do
      igniter =
        test_project(
          files: %{"LICENSES/Apache-2.0.txt" => @apache, "LICENSES/CC0-1.0.txt" => "CC0\n"}
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> refute_creates("LICENSE.md")
        |> assert_has_patch("mix.exs", ~s( + |      licenses: ["Apache-2.0"],))

      assert igniter.notices == []
    end

    test "a REUSE LICENSES directory without Apache-2.0 isn't said to be Apache-2.0" do
      igniter =
        test_project(files: %{"LICENSES/MIT.txt" => @mit})
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> refute_creates("LICENSE.md")

      refute diff(igniter, only: "mix.exs") =~ "licenses"
      assert [_] = igniter.notices
    end

    test "no Apache-2.0 text is added to a project that declares another license" do
      package = """
      defp package do
        [licenses: ["MIT"]]
      end
      """

      igniter =
        test_project(
          files: %{"mix.exs" => mix_exs(project: "package: package()", functions: package)}
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> refute_creates("LICENSE.md")

      mix_diff = diff(igniter, only: "mix.exs")
      assert mix_diff =~ ~s(licenses: ["MIT"])
      refute mix_diff =~ "Apache"
      assert [notice] = igniter.notices
      assert notice =~ ~s(No license file was added: mix.exs says the license is ["MIT"])
    end

    test "a project that declares Apache-2.0 without a license file gets the text" do
      igniter =
        test_project(
          files: %{"mix.exs" => mix_exs(project: ~s(package: [licenses: ["Apache-2.0"]]))}
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> assert_creates("LICENSE.md", @apache)

      assert igniter.notices == []
    end
  end

  describe "cspell config" do
    @own_cspell ~s({"words": ["mine"]}\n)

    for path <- ~w(.cspell.json cspell.json cSpell.json .cspell.jsonc cspell.yaml .cspell.yml
              cspell.config.js cspell.config.yaml .cspell.config.toml .config/cspell.json
              .vscode/cspell.json) do
      test "an existing #{path} is kept and no second config is added" do
        igniter =
          test_project(files: %{unquote(path) => @own_cspell})
          |> Igniter.compose_task("nstandard.install", ["--yes"])
          |> assert_unchanged(unquote(path))

        if unquote(path) != ".cspell.json", do: refute_creates(igniter, ".cspell.json")
        assert igniter.warnings == []
        assert igniter.notices == []
      end
    end

    test "a cspell section in package.json is a config too" do
      test_project(files: %{"package.json" => ~s({"cspell": {"words": ["mine"]}}\n)})
      |> Igniter.compose_task("nstandard.install", ["--yes"])
      |> refute_creates(".cspell.json")
    end

    test "a package.json without one isn't" do
      test_project(files: %{"package.json" => ~s({"name": "assets"}\n)})
      |> Igniter.compose_task("nstandard.install", ["--yes"])
      |> assert_creates(".cspell.json")
    end
  end

  describe "linter deps that are already there" do
    test "are kept as they are, also with --yes" do
      deps = """
      {:ex_doc, ">= 0.0.0", only: :dev, runtime: false},
      {:credo, github: "rrrene/credo", only: [:dev, :test]},
      {:dialyxir, "~> 1.3"}
      """

      igniter =
        test_project(files: %{"mix.exs" => mix_exs(deps: deps)})
        |> Igniter.compose_task("nstandard.install", ["--yes"])

      mix_diff = diff(igniter, only: "mix.exs")

      assert mix_diff =~
               ~s(+ |      {:spellweaver, "~> 0.1.8", only: [:dev, :test], runtime: false})

      refute mix_diff =~ ~s(- |      {:ex_doc)
      refute mix_diff =~ ~s(- |      {:credo)
      refute mix_diff =~ ~s(+ |      {:credo)
      refute mix_diff =~ "~> 1.4"
      assert igniter.warnings == []
    end

    test "warn when an alias runs the linter in an environment the dep isn't in" do
      deps = """
      {:credo, "~> 1.7", only: :dev, runtime: false},
      {:dialyxir, "~> 1.4", only: [:test], runtime: false}
      """

      igniter =
        test_project(files: %{"mix.exs" => mix_exs(deps: deps)})
        |> Igniter.compose_task("nstandard.install", ["--yes"])

      assert Enum.sort(igniter.warnings) == [
               "credo is already in the deps in mix.exs with `only: [:dev]`, which was kept. " <>
                 "`mix precommit` runs `credo` in :test, so add :test to its `only`.",
               "dialyxir is already in the deps in mix.exs with `only: [:test]`, which was " <>
                 "kept. `mix check` runs `dialyzer` in :dev, so add :dev to its `only`."
             ]
    end

    test "don't warn about an alias of the project's own that doesn't run the linter" do
      aliases = """
      defp aliases do
        [precommit: ["format", "test"]]
      end
      """

      igniter =
        test_project(
          files: %{
            "mix.exs" =>
              mix_exs(
                project: "aliases: aliases()",
                deps: ~s({:credo, "~> 1.7", only: :dev, runtime: false}),
                functions: aliases
              )
          }
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])

      assert igniter.warnings == []
    end
  end

  describe "a mix.exs that already has some of it" do
    test "a check alias without the linters is kept, with a warning" do
      aliases = """
      defp aliases do
        [check: ["format --check-formatted", "credo"], precommit: ["format", "test"]]
      end
      """

      igniter =
        test_project(
          files: %{"mix.exs" => mix_exs(project: "aliases: aliases()", functions: aliases)}
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])

      mix_diff = diff(igniter, only: "mix.exs")
      refute mix_diff =~ "hex.audit"
      refute mix_diff =~ "preferred_envs"

      assert igniter.warnings == [
               "mix.exs already has a `check` alias, which was kept as it is. It doesn't run " <>
                 "`spellweaver.check`, `dialyzer`. Add them to run the linters with `mix check`."
             ]

      assert igniter.notices == [
               "mix.exs already has a `precommit` alias, which was kept as it is. It doesn't " <>
                 "run `credo --strict`, `spellweaver.check`, `dialyzer`. Add them to run the " <>
                 "linters with `mix precommit`."
             ]
    end

    test "the environment of a precommit alias that was already there stays as it was" do
      cli = """
      def cli do
        [preferred_envs: [precommit: :dev]]
      end
      """

      igniter =
        test_project(
          files: %{
            "mix.exs" => mix_exs(project: ~s(aliases: [precommit: ["format"]]), functions: cli)
          }
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])

      refute diff(igniter, only: "mix.exs") =~ "preferred_envs"
    end

    test "adds to keyword lists written inline in project/0, without adding functions" do
      project = """
      aliases: [setup: ["deps.get"]],
      dialyzer: [flags: [:unmatched_returns]],
      docs: [main: "Test"],
      package: [maintainers: ["Me"]]
      """

      igniter =
        test_project(files: %{"mix.exs" => mix_exs(project: project)})
        |> Igniter.compose_task("nstandard.install", ["--yes"])

      mix_diff = diff(igniter, only: "mix.exs")

      for function <- ~w(aliases dialyzer docs package) do
        refute mix_diff =~ "def #{function} do"
        refute mix_diff =~ "#{function}()"
      end

      assert mix_diff =~ "check: ["
      assert mix_diff =~ ~s(ignore_warnings: ".dialyzer_ignore.exs")
      assert mix_diff =~ ~s(extras: ["README.md"])
      assert mix_diff =~ ~s(licenses: ["Apache-2.0"])
      refute mix_diff =~ ~s(main: "readme")
      assert igniter.warnings == []
    end

    test "says what to add by hand where it can't find its way, and does the rest" do
      aliases = """
      defp aliases(_env), do: Keyword.new(setup: ["deps.get"])
      """

      igniter =
        test_project(
          files: %{
            "mix.exs" => mix_exs(project: "aliases: aliases(Mix.env())", functions: aliases)
          }
        )
        |> Igniter.compose_task("nstandard.install", ["--yes"])
        |> assert_creates(".credo.exs")
        |> assert_has_patch("mix.exs", ~s( + |      plt_add_apps: [:mix],))

      assert igniter.issues == []
      refute diff(igniter, only: "mix.exs") =~ "check:"

      assert Enum.any?(
               igniter.warnings,
               &(&1 =~ "Couldn't add `check` to `aliases` in mix.exs. Add it yourself: `check: [")
             )
    end
  end

  # A mix.exs like the one `mix new` makes, with more in `project/0`, in the
  # deps, and after the functions.
  defp mix_exs(opts) do
    """
    defmodule Test.MixProject do
      use Mix.Project

      def project do
        [
          app: :test,
          version: "0.1.0",
          elixir: "~> 1.17",
          start_permanent: Mix.env() == :prod,
          deps: deps()#{if opts[:project], do: ",\n" <> opts[:project]}
        ]
      end

      def application do
        [
          extra_applications: [:logger]
        ]
      end

      defp deps do
        [
          #{opts[:deps]}
        ]
      end

      #{opts[:functions]}
    end
    """
    |> Code.format_string!()
    |> IO.iodata_to_binary()
  end
end
