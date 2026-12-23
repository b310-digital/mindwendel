defmodule Mindwendel.ErrorDescriptionTest do
  use ExUnit.Case, async: true

  doctest Mindwendel.ErrorDescription, import: true

  test "keeps the reason of a failed database connection" do
    error = %DBConnection.ConnectionError{message: "connection refused"}

    assert Mindwendel.ErrorDescription.describe(error) == "connection refused"
  end
end
