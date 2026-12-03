defmodule Mix.Tasks.Nstandard.Install.Docs do
  @moduledoc false

  @spec short_doc() :: String.t()
  def short_doc do
    "Sets up a library with linting, CI and the files Hex publishing needs"
  end

  @spec example() :: String.t()
  def example do
    "mix igniter.install nstandard --weekly-ci --hex-release --no-docs-refresh"
  end

  @spec long_doc() :: String.t()
  def long_doc do
    """
    #{short_doc()}

    Adds linter dependencies and config, `mix check` and `mix precommit`
    aliases, docs and package metadata, a license, a changelog, a GitHub
    Actions CI workflow and Dependabot config.

    It only adds what is missing. Files, `mix.exs` settings, aliases and deps
    that are already there are kept as they are, including a license or a
    cspell config under another name. When that leaves the linters unable to
    run, the warnings at the end say what to change.

    It asks whether to add the optional GitHub Actions features below. Pass
    the options to answer up front, or `--yes` to accept them all. Each one is
    also a task of its own, to add it later.

    ## Example

    ```sh
    #{example()}
    ```

    ## Options

    * `--weekly-ci` - Run CI weekly, plus a job on the newest Elixir and
      Erlang/OTP releases, release candidates included. Later:
      `mix nstandard.gen.weekly_ci`.
    * `--hex-release` - Publish to Hex and create a GitHub release when a
      version tag is pushed. Later: `mix nstandard.gen.hex_release`.
    * `--docs-refresh` - Weekly rebuild and republish of the docs of released
      versions when a newer ExDoc is out. Needs `--hex-release`. Later:
      `mix nstandard.gen.docs_refresh`.
    """
  end
end

if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Nstandard.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()}"

    @moduledoc __MODULE__.Docs.long_doc()

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        # Groups allow for overlapping arguments for tasks by the same author
        # See the generators guide for more.
        group: :nstandard,
        # *other* dependencies to add
        # i.e `{:foo, "~> 2.0"}`
        adds_deps: [],
        # *other* dependencies to add and call their associated installers, if they exist
        # i.e `{:foo, "~> 2.0"}`
        installs: [],
        # An example invocation
        example: __MODULE__.Docs.example(),
        # A list of environments that this should be installed in.
        only: nil,
        # Dependency options applied to this installer's entry in `mix.exs`
        dep_opts: [runtime: false],
        # a list of positional arguments, i.e `[:file]`
        positional: [],
        # Other tasks your task composes using `Igniter.compose_task`, passing in the CLI argv
        # This ensures your option schema includes options from nested tasks
        composes: [
          "nstandard.gen.ci",
          "nstandard.gen.weekly_ci",
          "nstandard.gen.hex_release",
          "nstandard.gen.docs_refresh"
        ],
        # `OptionParser` schema
        schema: [weekly_ci: :boolean, hex_release: :boolean, docs_refresh: :boolean],
        # Default values for the options in the `schema`
        defaults: [],
        # CLI aliases
        aliases: [],
        # A list of options in the schema that are required
        required: []
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      weekly_ci? =
        ask(
          igniter,
          :weekly_ci,
          "Run CI weekly, also testing upcoming Elixir and Erlang/OTP versions?"
        )

      hex_release? =
        ask(
          igniter,
          :hex_release,
          "Publish to Hex and create a GitHub release when a version tag is pushed?"
        )

      docs_refresh? =
        hex_release? and
          ask(
            igniter,
            :docs_refresh,
            "Rebuild and republish the docs of released versions weekly when ExDoc updates?"
          )

      igniter
      |> Nstandard.Igniters.add_docs()
      |> Nstandard.Igniters.add_package()
      |> Nstandard.Igniters.add_linters()
      |> Nstandard.Igniters.add_bun_config()
      |> Nstandard.Igniters.add_dialyzer_ignore()
      |> Nstandard.Igniters.add_credo_config()
      |> Nstandard.Igniters.add_cspell_config()
      |> Nstandard.Igniters.add_license()
      |> Nstandard.Igniters.add_changelog()
      |> Igniter.compose_task("nstandard.gen.ci")
      |> maybe(weekly_ci?, &Igniter.compose_task(&1, "nstandard.gen.weekly_ci"))
      |> maybe(hex_release?, &Igniter.compose_task(&1, "nstandard.gen.hex_release"))
      |> maybe(docs_refresh?, &Igniter.compose_task(&1, "nstandard.gen.docs_refresh"))
      |> warn_docs_refresh_without_release(hex_release?)
      |> Nstandard.Igniters.add_dependabot()
    end

    # The option when given, the default answer (yes) with `--yes`, and
    # otherwise the answer to the question.
    defp ask(igniter, option, question) do
      case Keyword.fetch(igniter.args.options, option) do
        {:ok, answer} -> answer
        :error -> !!igniter.args.options[:yes] or Igniter.Util.IO.yes?(question)
      end
    end

    defp maybe(igniter, true, fun), do: fun.(igniter)
    defp maybe(igniter, false, _fun), do: igniter

    defp warn_docs_refresh_without_release(igniter, hex_release?) do
      if igniter.args.options[:docs_refresh] && !hex_release? do
        Igniter.add_warning(igniter, "Skipped --docs-refresh, it needs --hex-release.")
      else
        igniter
      end
    end
  end
else
  defmodule Mix.Tasks.Nstandard.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()} | Install `igniter` to use"

    @moduledoc __MODULE__.Docs.long_doc()

    use Mix.Task

    @impl Mix.Task
    def run(_argv), do: Nstandard.MissingIgniter.error("nstandard.install")
  end
end
