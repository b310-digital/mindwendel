defmodule Mindwendel.LogFormatterTest do
  use ExUnit.Case, async: true

  alias Mindwendel.LogFormatter

  @id "0a0a0a0a-0a0a-0a0a-0a0a-0a0a0a0a0a0a"

  defp format(msg, meta \\ %{}) do
    event = %{level: :error, msg: msg, meta: Map.put(meta, :time, 0)}
    line = LogFormatter.format(event, metadata: {:all_except, [:conn, :domain, :application]})
    # The line is still valid JSON
    Jason.decode!(line)
    line
  end

  test "removes ids from messages, in lower and upper case" do
    for id <- [@id, String.upcase(@id)] do
      line = format({:string, "GET /admin/brainstormings/#{id}/edit"})

      assert line =~ "GET /admin/brainstormings/[FILTERED]/edit"
      refute line =~ id
    end
  end

  test "removes ids from metadata and structured messages" do
    line = format({:report, %{brainstorming: %{id: @id}}}, %{user: @id, crash_reason: {@id, []}})

    assert line =~ "[FILTERED]"
    refute line =~ @id
  end

  test "removes ids with URL-encoded hyphens" do
    id = String.replace(@id, "-", "%2D")

    assert format({:string, "GET /brainstormings/#{id}"}) =~ "GET /brainstormings/[FILTERED]"
  end

  test "logs a neutral message if the message cannot be formatted" do
    line = format({:string, ["GET ", "/brainstormings/#{@id}/\xFF"]})

    assert line =~ "could not be formatted"
    refute line =~ @id
  end

  test "filters the admin id from the logged parameters" do
    params = %{"adminSecret" => @id, "admin_url_id" => @id, "vsn" => "2.0.0"}

    assert Phoenix.Logger.filter_values(params) ==
             %{"adminSecret" => "[FILTERED]", "admin_url_id" => "[FILTERED]", "vsn" => "2.0.0"}
  end

  test "logs crashes without the data of the process" do
    stacktrace = [
      {Mindwendel.Ideas, :create_idea, [%{body: "private"}], [file: ~c"ideas.ex", line: 1]}
    ]

    error = %KeyError{key: :name, term: %{body: "private"}}

    line = format({:string, "terminating, State: private"}, %{crash_reason: {error, stacktrace}})

    assert line =~ "Process crashed: KeyError"
    assert line =~ "Mindwendel.Ideas.create_idea/1"
    refute line =~ "private"
  end

  test "keeps other content" do
    assert format({:string, "Sent 200 in 5ms"}) =~ "Sent 200 in 5ms"
  end
end
