defmodule Mindwendel.DeletionScheduleTest do
  use ExUnit.Case, async: true

  alias Mindwendel.DeletionSchedule

  doctest DeletionSchedule, import: true

  @now ~U[2027-12-30 10:00:00Z]

  test "uses the configured deletion period" do
    text = DeletionSchedule.describe(@now, 7, "@midnight")

    assert text =~ "after 7 days"
    assert text =~ "deleted on 01-07-2028"
  end

  test "uses the configured cleanup schedule" do
    # The period ends on Saturday, 01-29-2028, the cleanup runs on Sundays and on the 1st
    assert DeletionSchedule.describe(@now, 30, "0 12 * * *") =~ "deleted on 01-29-2028"
    assert DeletionSchedule.describe(@now, 30, "@weekly") =~ "deleted on 01-30-2028"
    assert DeletionSchedule.describe(@now, 30, "@monthly") =~ "deleted on 02-01-2028"
  end

  test "does not name a date if the schedule has no next run" do
    assert DeletionSchedule.describe(@now, 30, "@reboot") =~ "next cleanup is unknown"
  end

  test "reads the configuration by default" do
    days =
      Application.fetch_env!(:mindwendel, :options)[:feature_brainstorming_removal_after_days]

    assert DeletionSchedule.describe() =~ ~r/after #{days} days .* deleted on \d\d-\d\d-\d{4}\./
  end
end
