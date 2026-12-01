if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Nstandard.Gen.DocsRefresh do
    @shortdoc "Adds a GitHub Actions workflow that republishes old docs when ExDoc updates"

    @moduledoc """
    #{@shortdoc}

    Adds `.github/workflows/docs.yml`. Every Thursday it finds the releases on
    Hex whose docs were built with an older ExDoc than the latest, rebuilds
    their docs from their `vX.Y.Z` tag with the newest ExDoc their `mix.exs`
    allows, and republishes them.

    It publishes from the `hex` GitHub environment with Hex Workload Identity,
    or with the `HEX_API_KEY` repository secret when that is set, the same as
    `mix nstandard.gen.hex_release`.
    """

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :nstandard, example: "mix nstandard.gen.docs_refresh"}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      Nstandard.Igniters.add_docs_workflow(igniter)
    end
  end
else
  defmodule Mix.Tasks.Nstandard.Gen.DocsRefresh do
    @shortdoc "Adds a GitHub Actions workflow that republishes old docs when ExDoc updates | Install `igniter` to use"
    @moduledoc @shortdoc

    use Mix.Task

    @impl Mix.Task
    def run(_argv), do: Nstandard.MissingIgniter.error("nstandard.gen.docs_refresh")
  end
end
