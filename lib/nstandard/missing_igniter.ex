defmodule Nstandard.MissingIgniter do
  @moduledoc false

  # What nstandard's Mix tasks do when igniter isn't available.
  @spec error(String.t()) :: no_return()
  def error(task) do
    Mix.shell().error("""
    The task '#{task}' requires igniter. Please install igniter and try again.

    For more information, see: https://hexdocs.pm/igniter/readme.html#installation
    """)

    exit({:shutdown, 1})
  end
end
