defmodule Mindwendel.Brainstormings.EmptyTest do
  # Not async, as one test replaces the globally configured storage provider
  use Mindwendel.DataCase, async: false

  alias Mindwendel.Attachments
  alias Mindwendel.Brainstormings
  alias Mindwendel.Brainstormings.Idea
  alias Mindwendel.Factory
  alias Mindwendel.Services.StorageService

  defmodule StubStorage do
    def delete_object(_bucket, _path), do: Application.get_env(:mindwendel, :stub_delete).()
  end

  setup do
    user = Factory.insert!(:user)
    # The user takes part in both brainstormings
    %{user: user, emptied: insert_board(user), other: insert_board(user)}
  end

  test "deletes exactly the lanes, ideas and files of the brainstorming", context do
    %{emptied: emptied, other: other} = context
    # A file that no longer belongs to an idea is not part of the brainstorming either
    unattached = insert_file(nil)
    before = snapshot()

    assert {:ok, _} = Brainstormings.empty(emptied.brainstorming)

    remaining = snapshot()

    # Compares complete rows of all tables: nothing else is deleted, changed or added
    assert remaining ==
             Map.new(before, fn {table, rows} -> {table, rows -- emptied.rows[table]} end)

    # Guards against a fixture that misses a table
    changed_tables = for {table, rows} <- before, rows != remaining[table], do: table

    assert Enum.sort(changed_tables) ==
             ~w(idea_comments idea_files idea_idea_labels ideas lanes likes links)a

    for file <- emptied.files, do: refute(File.exists?(storage_path(file)))

    for file <- [unattached | other.files],
        do: assert(StorageService.get_file(file.path) == {:ok, "content of #{file.name}"})
  end

  test "keeps ideas of other brainstormings that are in a lane of the brainstorming", context do
    %{emptied: emptied, other: other} = context

    idea =
      Factory.insert!(:idea,
        brainstorming: other.brainstorming,
        lane: hd(emptied.brainstorming.lanes)
      )

    file = insert_file(idea)

    assert {:ok, _} = Brainstormings.empty(emptied.brainstorming)

    assert Repo.get(Idea, idea.id).brainstorming_id == other.brainstorming.id
    assert Repo.reload(file).idea_id == idea.id
    assert {:ok, _} = StorageService.get_file(file.path)
  end

  test "keeps everything and stops at the first file that cannot be deleted", context do
    %{emptied: emptied} = context
    before = snapshot()

    stub_storage(fn ->
      send(self(), :delete)
      {:error, :timeout}
    end)

    assert Brainstormings.empty(emptied.brainstorming) == {:error, :attachments_not_deleted}
    assert snapshot() == before
    assert_received :delete
    refute_received :delete
  end

  test "keeps the ideas if a file is uploaded in the meantime", %{emptied: emptied} do
    idea_id = hd(emptied.files).idea_id

    stub_storage(fn ->
      Repo.get_by(Attachments.File, name: "late") ||
        Factory.insert!(:file, idea_id: idea_id, name: "late", path: "late")

      {:ok, %{}}
    end)

    assert Brainstormings.empty(emptied.brainstorming) == {:error, :attachments_not_deleted}
    assert Repo.get_by(Attachments.File, name: "late").idea_id == idea_id
  end

  test "succeeds if someone else deletes the files at the same time", %{emptied: emptied} do
    stub_storage(fn ->
      Repo.delete_all(Attachments.File)
      {:ok, %{}}
    end)

    assert {:ok, _} = Brainstormings.empty(emptied.brainstorming)
  end

  defp stub_storage(delete) do
    provider = Application.fetch_env!(:mindwendel, :s3_storage_provider)
    Application.put_env(:mindwendel, :s3_storage_provider, StubStorage)
    Application.put_env(:mindwendel, :stub_delete, delete)

    on_exit(fn ->
      Application.put_env(:mindwendel, :s3_storage_provider, provider)
      Application.delete_env(:mindwendel, :stub_delete)
    end)
  end

  # A brainstorming with two lanes, a full idea in each of them and an idea without a lane.
  # `rows` are the rows that belong to its lanes and ideas.
  defp insert_board(user) do
    before = snapshot()

    brainstorming =
      Factory.insert!(:brainstorming,
        users: [user],
        moderating_users: [user],
        creating_user: user,
        lanes: []
      )

    without_ideas = snapshot()

    lanes =
      for position <- 1..2,
          do: Factory.insert!(:lane, brainstorming_id: brainstorming.id, position_order: position)

    files =
      for lane <- [nil | lanes] do
        idea =
          Factory.insert!(:idea,
            brainstorming: brainstorming,
            lane: lane,
            user_id: user.id,
            idea_labels: Enum.take(brainstorming.labels, 2)
          )

        Factory.insert!(:like, idea_id: idea.id, user_id: user.id)
        Factory.insert!(:comment, idea_id: idea.id, user_id: user.id, body: "comment")
        Factory.insert!(:link, idea_id: idea.id, url: "https://example.com")
        insert_file(idea)
      end

    # The setup adds rows only
    assert Enum.all?(before, fn {table, rows} -> rows -- without_ideas[table] == [] end)

    rows = Map.new(snapshot(), fn {table, rows} -> {table, rows -- without_ideas[table]} end)
    %{brainstorming: %{brainstorming | lanes: lanes}, files: files, rows: rows}
  end

  defp insert_file(idea) do
    name = "#{Ecto.UUID.generate()}.pdf"
    tmp_path = Path.join(System.tmp_dir!(), name)
    File.write!(tmp_path, "content of #{name}")
    {:ok, path} = StorageService.store_file(name, tmp_path, "application/pdf")
    File.rm!(tmp_path)

    file = Factory.insert!(:file, idea_id: idea && idea.id, name: name, path: path)
    on_exit(fn -> File.rm(storage_path(file)) end)
    file
  end

  defp storage_path(file), do: Path.join("priv/static", file.path)

  # All rows of all tables
  defp snapshot do
    %{rows: tables} =
      Repo.query!(
        "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename"
      )

    Map.new(tables, fn [table] ->
      %{rows: rows} = Repo.query!(~s|SELECT to_jsonb(t) FROM "#{table}" t ORDER BY 1|)
      {String.to_atom(table), List.flatten(rows)}
    end)
  end
end
