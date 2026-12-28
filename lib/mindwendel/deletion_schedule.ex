defmodule Mindwendel.DeletionSchedule do
  @moduledoc """
  Describes when the scheduled cleanup deletes brainstormings.
  """
  alias Oban.Cron.Expression

  @doc """
  Returns a text with the current time, the deletion period and the date on which a
  brainstorming created now would be deleted.

  ## Examples

      iex> describe(~U[2027-12-30 10:00:00Z], 30, "@midnight")
      "Current time: 12-30-2027 10:00 UTC. Brainstormings are deleted after 30 days without access. A brainstorming created now would be deleted on 01-30-2028."

  """
  def describe(now \\ DateTime.utc_now(), days \\ option(:days), cron \\ option(:cron)) do
    "Current time: #{Calendar.strftime(now, "%m-%d-%Y %H:%M %Z")}. " <>
      "Brainstormings are deleted after #{days} days without access. " <>
      describe_deletion(deletion_time(now, days, cron))
  end

  # The cleanup deletes a brainstorming on its first run after the period has passed
  defp deletion_time(now, days, cron) do
    with {:ok, expression} <- Expression.parse(cron),
         do: expression |> Expression.next_at(DateTime.add(now, days, :day))
  end

  defp describe_deletion(%DateTime{} = time),
    do: "A brainstorming created now would be deleted on #{Calendar.strftime(time, "%m-%d-%Y")}."

  # E.g. the schedule "@reboot" has no next run
  defp describe_deletion(_unknown), do: "The date of the next cleanup is unknown."

  defp option(:days), do: options()[:feature_brainstorming_removal_after_days]
  defp option(:cron), do: options()[:feature_brainstorming_removal_cron]

  defp options, do: Application.fetch_env!(:mindwendel, :options)
end
