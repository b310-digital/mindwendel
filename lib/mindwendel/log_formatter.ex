defmodule Mindwendel.LogFormatter do
  @moduledoc """
  JSON log formatter that removes all UUIDs from the formatted log line and the data from
  crash reports.

  The ids of brainstormings grant access to them, so they must not be readable in the logs.
  Filtering the finished line includes request paths and metadata. Crash reports contain the
  last message and the state of the process, e.g. ideas, so only the error is logged.
  """
  alias LoggerJSON.Formatters.Basic
  alias Mindwendel.ErrorDescription

  # Links also work with URL-encoded hyphens (%2D)
  @uuid ~r/[0-9a-f]{8}(?:(?:-|%2D)[0-9a-f]{4}){3}(?:-|%2D)[0-9a-f]{12}/i

  def format(event, opts) do
    event
    |> remove_crash_data()
    |> Basic.format(opts)
    |> IO.iodata_to_binary()
    |> String.replace(@uuid, "[FILTERED]")
  rescue
    # E.g. invalid UTF-8 in a request path. Without this, Erlang logs the unfiltered event.
    error ->
      message = "Log message could not be formatted: #{ErrorDescription.describe(error)}"

      %{event | msg: {:string, message}, meta: Map.take(event.meta, [:time])}
      |> Basic.format(opts)
      |> IO.iodata_to_binary()
  end

  defp remove_crash_data(%{meta: %{crash_reason: {error, stacktrace}} = meta} = event)
       when is_list(stacktrace) do
    message = "Process crashed: " <> ErrorDescription.describe(error, stacktrace)
    %{event | msg: {:string, message}, meta: Map.delete(meta, :crash_reason)}
  end

  defp remove_crash_data(event), do: event
end
