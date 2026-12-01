if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Nstandard.Gen.HexRelease do
    @shortdoc "Adds a GitHub Actions workflow that publishes to Hex on version tags"

    @moduledoc """
    #{@shortdoc}

    Adds `.github/workflows/release.yml`. When a tag like `v1.2.3` is pushed,
    it runs CI, checks the tag against the version in `mix.exs`, runs
    `mix hex.publish`, and creates a GitHub release with that version's
    section of `CHANGELOG.md` as the notes.

    It publishes from the `hex` GitHub environment with Hex Workload Identity,
    or with the `HEX_API_KEY` repository secret when that is set.

    Also runs `mix nstandard.gen.ci`, since the release workflow runs `ci.yml`.
    """

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :nstandard,
        example: "mix nstandard.gen.hex_release",
        composes: ["nstandard.gen.ci"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      igniter
      |> Igniter.compose_task("nstandard.gen.ci")
      |> Nstandard.Igniters.add_release_workflow()
    end
  end
else
  defmodule Mix.Tasks.Nstandard.Gen.HexRelease do
    @shortdoc "Adds a GitHub Actions workflow that publishes to Hex on version tags | Install `igniter` to use"
    @moduledoc @shortdoc

    use Mix.Task

    @impl Mix.Task
    def run(_argv), do: Nstandard.MissingIgniter.error("nstandard.gen.hex_release")
  end
end
