defmodule Mindwendel.Attachments.Link do
  use Mindwendel.Schema
  import Ecto.Changeset
  alias Mindwendel.Brainstormings.Idea

  schema "links" do
    field :url, :string, redact: true
    field :title, :string, redact: true
    field :description, :string, redact: true
    field :img_preview_url, :string, redact: true
    belongs_to :idea, Idea

    timestamps()
  end

  @doc false
  def changeset(link, attrs) do
    link
    |> cast(attrs, [:url, :desciption, :title, :img_preview_url, :idea_id])
    |> validate_required([:url, :idea_id])
  end
end
