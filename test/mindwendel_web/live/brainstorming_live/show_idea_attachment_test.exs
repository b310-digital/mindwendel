defmodule MindwendelWeb.BrainstormingLive.ShowIdeaAttachmentTest do
  use MindwendelWeb.ConnCase, async: true
  use Mindwendel.ChatCompletionsCase, async: true
  import Phoenix.LiveViewTest

  alias Mindwendel.Factory
  alias Mindwendel.Ideas

  @image_path Path.join([__DIR__, "..", "..", "..", "fixtures", "test_image.png"])

  setup %{conn: conn} do
    disable_ai()
    brainstorming = Factory.insert!(:brainstorming)
    lane = hd(brainstorming.lanes)
    user = Factory.insert!(:user)

    idea = Factory.insert!(:idea, brainstorming: brainstorming, lane: lane, user_id: user.id)

    %{
      brainstorming: brainstorming,
      lane: lane,
      user: user,
      idea: idea,
      conn: init_test_session(conn, %{current_user_id: user.id})
    }
  end

  describe "file paths sent by the client" do
    setup do
      name = "server-file-#{Ecto.UUID.generate()}.txt"
      path = Path.join(System.tmp_dir!(), name)
      stored_path = "priv/static/uploads/encrypted-#{name}"
      File.write!(path, "content")

      on_exit(fn ->
        File.rm(path)
        File.rm(stored_path)
      end)

      params = %{"idea" => %{"body" => "text", "tmp_attachments" => [%{"path" => path}]}}
      %{path: path, stored_path: stored_path, params: params}
    end

    for {event, function} <- [validate: :render_change, save: :render_submit] do
      test "are ignored on #{event} of a new idea", context do
        %{conn: conn, brainstorming: brainstorming, lane: lane} = context
        url = ~p"/brainstormings/#{brainstorming.id}/lanes/#{lane.id}/new_idea"
        {:ok, view, _html} = live(conn, url)

        view |> element("#idea-form") |> unquote(function)(context.params)

        assert_server_file_untouched(context)
      end

      test "are ignored on #{event} of an existing idea", context do
        %{conn: conn, brainstorming: brainstorming, idea: idea} = context
        url = ~p"/brainstormings/#{brainstorming.id}/ideas/#{idea.id}/edit"
        {:ok, view, _html} = live(conn, url)

        view |> element("#idea-form") |> unquote(function)(context.params)

        assert_server_file_untouched(context)
        assert Ideas.get_idea!(idea.id).files == []
      end
    end
  end

  test "stores an uploaded file when creating an idea", context do
    %{conn: conn, brainstorming: brainstorming, lane: lane} = context
    url = ~p"/brainstormings/#{brainstorming.id}/lanes/#{lane.id}/new_idea"
    {:ok, view, _html} = live(conn, url)

    upload_and_save(view, "with upload")

    idea = Enum.find(Ideas.list_ideas(), &(&1.body == "with upload"))
    assert_downloadable(conn, Ideas.get_idea!(idea.id).files, ["test_image.png"])
  end

  test "adds uploaded files to an existing idea up to the limit", context do
    %{conn: conn, brainstorming: brainstorming, idea: idea} = context
    url = ~p"/brainstormings/#{brainstorming.id}/ideas/#{idea.id}/edit"

    for _ <- 1..2 do
      {:ok, view, _html} = live(conn, url)
      upload_and_save(view, "updated")
    end

    assert_downloadable(conn, Ideas.get_idea!(idea.id).files, ["test_image.png", "test_image.png"])

    {:ok, view, _html} = live(conn, url)
    assert upload_and_save(view, "updated") =~ "Too many files selected"
    assert length(Ideas.get_idea!(idea.id).files) == 2
  end

  defp assert_server_file_untouched(%{path: path, stored_path: stored_path}) do
    assert File.exists?(path)
    refute File.exists?(stored_path)
  end

  defp upload_and_save(view, body) do
    view
    |> file_input("#idea-form", :attachment, [
      %{name: "test_image.png", content: File.read!(@image_path), type: "image/png"}
    ])
    |> render_upload("test_image.png")

    view |> form("#idea-form", idea: %{body: body}) |> render_submit()
  end

  defp assert_downloadable(conn, files, names) do
    on_exit(fn -> Enum.each(files, &File.rm(Path.join("priv/static", &1.path))) end)

    assert Enum.map(files, & &1.name) == names

    for file <- files do
      assert conn |> get(~p"/files/#{file.id}") |> response(200) == File.read!(@image_path)
    end
  end
end
