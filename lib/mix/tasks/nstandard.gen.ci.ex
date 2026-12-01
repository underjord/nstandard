if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Nstandard.Gen.Ci do
    @shortdoc "Adds a GitHub Actions workflow that lints and tests the library"

    @moduledoc """
    #{@shortdoc}

    Adds `.github/workflows/ci.yml`, which runs on pull requests and pushes to
    `main`, on the Elixir and Erlang/OTP minor versions this task runs with.
    The weekly and release workflows run it too.

    Leaves an existing `ci.yml` as it is.
    """

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :nstandard, example: "mix nstandard.gen.ci"}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      Nstandard.Igniters.add_ci(igniter)
    end
  end
else
  defmodule Mix.Tasks.Nstandard.Gen.Ci do
    @shortdoc "Adds a GitHub Actions workflow that lints and tests the library | Install `igniter` to use"
    @moduledoc @shortdoc

    use Mix.Task

    @impl Mix.Task
    def run(_argv), do: Nstandard.MissingIgniter.error("nstandard.gen.ci")
  end
end
