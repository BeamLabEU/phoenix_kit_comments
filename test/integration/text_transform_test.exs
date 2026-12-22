defmodule PhoenixKitComments.Web.TextTransformTest do
  @moduledoc """
  The host's `text_transform`: what people type and read in a box can differ
  from what is stored (the projects module's `#ACME-42` for the full mention
  token of a task). `:write` rewrites a new comment, a reply and an edit as
  it is submitted; `:edit` the stored text an edit box opens on and a
  picked suggestion. A host bug in the function never loses the text.
  """
  use PhoenixKitComments.LiveCase

  alias PhoenixKit.Users.Roles
  alias PhoenixKitComments.Comment
  alias PhoenixKitComments.Test.HostLive
  alias PhoenixKitComments.Web.CommentsComponent

  setup do
    PhoenixKit.Settings.update_boolean_setting_with_module("comments_enabled", true, "comments")

    on_exit(fn ->
      PhoenixKit.Settings.update_boolean_setting_with_module("comments_enabled", true, "comments")

      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_rich_text",
        true,
        "comments"
      )
    end)

    user = user_fixture()
    %{user: user, scope: fake_scope(user: user), resource_uuid: Ecto.UUID.generate()}
  end

  defp token, do: "#[test_resource:#{HostLive.ref_uuid()}|REF-1]"

  defp open(conn, scope, resource_uuid, transform) do
    {:ok, view, _html} =
      conn
      |> put_test_scope(scope)
      |> live("/en/test/thread/#{resource_uuid}?transform=#{transform}")

    view
  end

  defp post_text(view, text) do
    view |> element("button[phx-click='open_composer']") |> render_click()
    view |> element("form[phx-submit='add_comment']") |> render_submit(%{"comment" => text})
  end

  defp stored(resource_uuid) do
    "test_resource" |> PhoenixKitComments.list_comments(resource_uuid) |> Enum.map(& &1.content)
  end

  describe "on write" do
    test "a new comment is stored as the host writes it", %{
      conn: conn,
      scope: scope,
      resource_uuid: r
    } do
      conn |> open(scope, r, "short") |> post_text("See #REF-1 please")
      assert stored(r) == ["See #{token()} please"]
    end

    test "a reply is too", %{conn: conn, scope: scope, user: user, resource_uuid: r} do
      {:ok, parent} =
        PhoenixKitComments.create_comment("test_resource", r, user.uuid, %{content: "parent"})

      view = open(conn, scope, r, "short")

      view
      |> element("button[phx-click='reply_to'][phx-value-id='#{parent.uuid}']")
      |> render_click()

      view
      |> element("form[phx-submit='add_comment']")
      |> render_submit(%{"comment" => "On #REF-1"})

      assert "On #{token()}" in stored(r)
    end

    test "an edit opens on the host's text and saves back to the stored one", %{
      conn: conn,
      scope: scope,
      user: user,
      resource_uuid: r
    } do
      {:ok, comment} =
        PhoenixKitComments.create_comment("test_resource", r, user.uuid, %{
          content: "Done in #{token()}"
        })

      view = open(conn, scope, r, "short")

      html =
        view
        |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
        |> render_click()

      # The edit box holds the short form, not the token.
      assert html =~ "Done in #REF-1"

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => "Done in #REF-1, really"})

      assert Repo.get!(Comment, comment.uuid).content == "Done in #{token()}, really"
    end

    test "without the attr, text is stored as typed", %{
      conn: conn,
      scope: scope,
      resource_uuid: r
    } do
      {:ok, view, _} = conn |> put_test_scope(scope) |> live("/en/test/thread/#{r}")
      post_text(view, "See #REF-1")
      assert stored(r) == ["See #REF-1"]
    end
  end

  describe "a host function that fails keeps the text" do
    for kind <- ~w(raises junk throws) do
      test "#{kind}", %{conn: conn, scope: scope, user: user, resource_uuid: r} do
        view = open(conn, scope, r, unquote(kind))
        post_text(view, "Kept as typed")
        assert stored(r) == ["Kept as typed"]

        {:ok, comment} =
          PhoenixKitComments.create_comment("test_resource", r, user.uuid, %{content: "Mine"})

        view = open(conn, scope, r, unquote(kind))

        html =
          view
          |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
          |> render_click()

        assert html =~ "Mine"
      end
    end
  end

  test "transform_text/3 passes anything but a string through" do
    assigns = %{text_transform: fn _stage, text -> String.upcase(text) end}
    assert CommentsComponent.transform_text(assigns, :write, "abc") == "ABC"
    assert CommentsComponent.transform_text(assigns, :write, nil) == nil
    assert CommentsComponent.transform_text(%{}, :edit, "abc") == "abc"
    assert CommentsComponent.transform_text(%{text_transform: :nope}, :edit, "abc") == "abc"
    assert CommentsComponent.transform_text(%{text_transform: fn _ -> "x" end}, :edit, "a") == "a"
    # Bytes that are no text would fail at the database: kept as written.
    assert CommentsComponent.transform_text(
             %{text_transform: fn _, _ -> <<255>> end},
             :write,
             "a"
           ) ==
             "a"
  end

  describe "a picked suggestion" do
    setup do
      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_rich_text",
        true,
        "comments"
      )

      :ok
    end

    test "is shown the way the host shows stored text", %{
      conn: conn,
      scope: scope,
      resource_uuid: r
    } do
      ada = user_fixture(%{first_name: "Ada", last_name: "Lovelace", username: "ada"})
      {:ok, _} = Roles.assign_role(ada, "Admin")

      view = open(conn, scope, r, "picks")
      html = view |> element("button[phx-click='open_composer']") |> render_click()
      [_, editor_id] = Regex.run(~r{id="(pk-comments:test-thread:draft:[^"]+)"}, html)

      Phoenix.LiveView.send_update(view.pid, CommentsComponent,
        id: "test-thread",
        leaf: {:leaf_suggest, %{editor_id: editor_id, trigger: "@", query: "ada", seq: 3}}
      )

      render(view)
      assert_push_event(view, "leaf-suggestions:" <> ^editor_id, %{seq: 3, results: results})
      assert results != []
      assert Enum.all?(results, &(&1.value == "@picked"))
    end
  end
end
