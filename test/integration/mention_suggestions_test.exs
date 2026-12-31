defmodule PhoenixKitComments.Integration.MentionSuggestionsTest do
  @moduledoc """
  The rich composer's `@` typeahead (a host's report, 2026-11-18: in the
  Leaf composer `@` showed no list and a typed name stayed text): what the
  component answers the editor, the host's people first, and the host's
  warning for a person who will not hear of the comment.
  """

  use PhoenixKitComments.DataCase, async: false

  import PhoenixKitComments.LiveCase, only: [fake_scope: 1]

  alias Phoenix.LiveView.Utils
  alias PhoenixKit.Users.Roles
  alias PhoenixKitComments.Web.CommentsComponent

  setup do
    {:ok, _} = PhoenixKit.Settings.update_boolean_setting("mentions_enabled", true)
    :ok
  end

  test "the host's people come first, in its order, then everyone else, each once" do
    viewer = user_fixture()
    first = user_fixture(%{username: "zed_first"})

    rows =
      CommentsComponent.mention_suggestions(
        %{
          current_user: viewer,
          pk_scope: nil,
          mention_people: [%{uuid: first.uuid, title: "Zed First", subtitle: "On this task"}]
        },
        "@",
        ""
      )

    assert [%{label: "Zed First", sublabel: "On this task", value: value} | rest] = rows
    assert value == "@[user:#{first.uuid}|Zed First]"

    # The rest come from core's search (its own rules decide who is
    # offered); the host's person is never repeated among them.
    values = Enum.map(rest, & &1.value)
    refute Enum.any?(values, &String.contains?(&1, first.uuid))
  end

  test "a typed query narrows the host's people too" do
    viewer = user_fixture()
    anna = user_fixture()

    people = [%{uuid: anna.uuid, title: "Anna Kask", subtitle: nil}]

    assert [%{label: "Anna Kask"} | _] =
             CommentsComponent.mention_suggestions(
               %{current_user: viewer, pk_scope: nil, mention_people: people},
               "@",
               "kas"
             )

    refute Enum.any?(
             CommentsComponent.mention_suggestions(
               %{current_user: viewer, pk_scope: nil, mention_people: people},
               "@",
               "nobody-like-this"
             ),
             &(&1.label == "Anna Kask")
           )
  end

  # What the editor sends to the browser for these rows: Leaf keeps only the
  # parts of a row it knows.
  defp shown(rows) do
    message = %{action: :suggestions, trigger: "@", query: "", seq: 1, results: rows}
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, id: "editor"}}
    {:ok, socket} = Leaf.update(message, socket)
    [[_event, %{results: results}]] = Utils.get_push_events(socket)
    results
  end

  test "core's people show their photo, else their initials" do
    viewer = user_fixture()
    photo = "https://photos.example.com/anna.jpg"
    n = System.unique_integer([:positive])

    for {first, fields} <- [{"Anna", %{"oauth_avatar_url" => photo}}, {"Mart", %{}}] do
      user = user_fixture(%{first_name: first, last_name: "Kask#{n}", custom_fields: fields})
      {:ok, _} = Roles.assign_role(user, "Admin")
    end

    faces = fn permissions ->
      scope = fake_scope(user: viewer, permissions: permissions)

      [%{label: "Anna" <> _, avatar: anna}, %{label: "Mart" <> _, avatar: mart}] =
        %{current_user: viewer, pk_scope: scope, host_pk_scope?: true}
        |> CommentsComponent.mention_suggestions("@", "Kask#{n}")
        |> shown()
        |> Enum.sort_by(& &1.label)

      assert %{url: ^photo, initials: "AK"} = anna
      mart
    end

    # Someone who may see people's emails gets the Gravatar address as well; the
    # editor keeps the initials under it, for a person who has no picture there.
    assert %{url: "https://www.gravatar.com/avatar/" <> _, initials: "MK"} = faces.(["users"])

    # The address holds a hash of the email: nobody else gets it.
    assert %{url: "", initials: "MK"} = faces.(["comments"])
  end

  test "a host's person may bring an avatar; without one the icon stays" do
    viewer = user_fixture()
    [a, b, c] = for _ <- 1..3, do: Ecto.UUID.generate()

    people = [
      %{uuid: a, title: "Anna Kask", avatar: %{url: "/files/anna.jpg", initials: "AK"}},
      %{uuid: b, title: "Mart Kask"},
      %{uuid: c, title: "Pille Kask", avatar: %{url: nil, initials: ""}}
    ]

    rows =
      CommentsComponent.mention_suggestions(
        %{current_user: viewer, pk_scope: nil, mention_people: people},
        "@",
        "kask"
      )

    assert [%{avatar: %{url: "/files/anna.jpg", initials: "AK"}, value: value}, mart, pille | _] =
             shown(rows)

    assert value == "@[user:#{a}|Anna Kask]"
    for row <- [mart, pille], do: assert(row.icon == "hero-user" and not is_map_key(row, :avatar))
  end

  test "an unknown trigger answers nothing" do
    assert CommentsComponent.mention_suggestions(%{}, "/", "x") == []
  end
end
