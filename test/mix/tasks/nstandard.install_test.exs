defmodule Mix.Tasks.Nstandard.InstallTest do
  use ExUnit.Case, async: true
  import Igniter.Test

  alias Igniter.Project.Deps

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

  test "--yes replaces existing linter deps without asking" do
    test_project()
    |> Deps.add_dep({:ex_doc, ">= 0.0.0", only: :dev, runtime: false})
    |> apply_igniter!()
    |> Igniter.compose_task("nstandard.install", ["--yes"])
    |> assert_has_patch("mix.exs", """
     - |      {:ex_doc, ">= 0.0.0", only: :dev, runtime: false}
     + |      {:ex_doc, "~> 0.40", only: [:dev, :test], runtime: false},
    """)
  end

  test "re-running keeps existing files as they are, with a warning" do
    igniter =
      test_project(
        files: %{
          ".credo.exs" => "%{configs: []}\n",
          ".github/workflows/release.yml" => "name: My own release\n"
        }
      )
      |> Igniter.compose_task("nstandard.install", ["--yes"])
      |> assert_unchanged([".credo.exs", ".github/workflows/release.yml"])

    assert ".credo.exs: File already exists" in igniter.warnings
    assert ".github/workflows/release.yml: File already exists" in igniter.warnings
  end
end
