if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Nstandard.Gen.WeeklyCi do
    @shortdoc "Adds a GitHub Actions workflow that runs CI weekly and tries upcoming Elixir/OTP"

    @moduledoc """
    #{@shortdoc}

    Adds `.github/workflows/weekly.yml`, which runs the CI workflow every
    Monday to catch breakage that doesn't come from a commit, plus a job on the
    newest Elixir and Erlang/OTP releases, release candidates included.

    Also runs `mix nstandard.gen.ci`, since the weekly workflow runs `ci.yml`.
    """

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :nstandard,
        example: "mix nstandard.gen.weekly_ci",
        composes: ["nstandard.gen.ci"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      igniter
      |> Igniter.compose_task("nstandard.gen.ci")
      |> Nstandard.Igniters.add_weekly_ci_workflow()
    end
  end
else
  defmodule Mix.Tasks.Nstandard.Gen.WeeklyCi do
    @shortdoc "Adds a GitHub Actions workflow that runs CI weekly and tries upcoming Elixir/OTP | Install `igniter` to use"
    @moduledoc @shortdoc

    use Mix.Task

    @impl Mix.Task
    def run(_argv), do: Nstandard.MissingIgniter.error("nstandard.gen.weekly_ci")
  end
end
