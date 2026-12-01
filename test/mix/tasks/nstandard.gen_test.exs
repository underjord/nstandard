defmodule Mix.Tasks.Nstandard.GenTest do
  use ExUnit.Case, async: true
  import Igniter.Test

  @workflows ".github/workflows/"
  @all ["ci.yml", "weekly.yml", "release.yml", "docs.yml"]

  for {task, creates} <- [
        {"nstandard.gen.ci", ["ci.yml"]},
        {"nstandard.gen.weekly_ci", ["ci.yml", "weekly.yml"]},
        {"nstandard.gen.hex_release", ["ci.yml", "release.yml"]},
        {"nstandard.gen.docs_refresh", ["docs.yml"]}
      ] do
    test "#{task} adds #{Enum.join(creates, " and ")}" do
      igniter = Igniter.compose_task(test_project(), unquote(task), [])

      for workflow <- @all do
        if workflow in unquote(creates) do
          assert_creates(igniter, @workflows <> workflow)
        else
          refute_creates(igniter, @workflows <> workflow)
        end
      end

      assert igniter.warnings == []
    end
  end

  test "adding a workflow later keeps the existing ci.yml without warnings" do
    igniter =
      test_project(files: %{(@workflows <> "ci.yml") => "name: My own CI\n"})
      |> Igniter.compose_task("nstandard.gen.hex_release", [])
      |> assert_creates(@workflows <> "release.yml")
      |> assert_unchanged(@workflows <> "ci.yml")

    assert igniter.warnings == []
  end

  test "nstandard.install composes the CI workflow once without warnings" do
    igniter = Igniter.compose_task(test_project(), "nstandard.install", ["--yes"])

    refute Enum.any?(igniter.warnings, &(&1 =~ "ci.yml")), inspect(igniter.warnings)
  end
end
