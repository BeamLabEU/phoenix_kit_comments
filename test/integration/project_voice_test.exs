defmodule PhoenixKitComments.Web.ProjectVoiceTest do
  @moduledoc """
  "Post as <project>" (`project_attribution`), driven through a host page.

  The box is a choice the person makes before or while writing, and the
  composer is re-rendered on every draft change. LiveView sets an input
  that does not have the focus back to what the server rendered, so a
  server that renders the host's default every time undoes the click, and
  the comment is published under the other identity.
  """
  use PhoenixKitComments.LiveCase

  import ExUnit.CaptureLog

  alias PhoenixKitComments.Test.HostLive

  @thread "#first-thread > [data-phx-component]"
  @box "form[phx-submit='add_comment'] input[name='post_as_project']"

  setup do
    PhoenixKit.Settings.update_boolean_setting_with_module("comments_enabled", true, "comments")

    PhoenixKit.Settings.update_boolean_setting_with_module(
      "comments_rich_text",
      false,
      "comments"
    )

    on_exit(fn ->
      PhoenixKit.Settings.update_boolean_setting_with_module("comments_enabled", true, "comments")
    end)

    user = user_fixture()
    %{user: user, scope: fake_scope(user: user), r: Ecto.UUID.generate()}
  end

  defp mount_host(%{conn: conn, scope: scope, r: r}, project),
    do: live(put_test_scope(conn, scope), "/en/test/thread/#{r}?project=#{project}")

  defp open_composer(view),
    do: view |> element("button[phx-click='open_composer']") |> render_click()

  defp composer(view), do: element(view, "form[phx-submit='add_comment']")

  defp the_comment(r) do
    [comment] = PhoenixKitComments.list_comments("test_resource", r)
    comment
  end

  describe "the box keeps what the person chose" do
    test "a tick made before typing is still there at Post", %{r: r} = ctx do
      {:ok, view, _html} = mount_host(ctx, "on")
      open_composer(view)
      refute has_element?(view, @box <> "[checked]")

      # The tick, then the first keystrokes: each is the form's change event.
      view |> composer() |> render_change(%{"post_as_project" => "on", "comment" => ""})
      view |> composer() |> render_change(%{"post_as_project" => "on", "comment" => "Hel"})

      # What the browser is told to show, and so what a submit carries.
      assert has_element?(view, @box <> "[checked]")

      view |> composer() |> render_submit(%{"comment" => "Hello"})

      comment = the_comment(r)
      assert comment.attribution_mode == "project"
      assert comment.attributed_project_uuid == HostLive.project_uuid()
      assert comment.author_display_name == "Acme"
    end

    test "a box unticked under a host default stays unticked", %{r: r} = ctx do
      {:ok, view, _html} = mount_host(ctx, "default_on")
      open_composer(view)
      assert has_element?(view, @box <> "[checked]")

      # A form whose box was unticked sends no `post_as_project` at all.
      view
      |> with_target(@thread)
      |> render_change("update_comment_draft", %{"comment" => "Just me"})

      refute has_element?(view, @box <> "[checked]")

      view |> composer() |> render_submit(%{"comment" => "Just me"})

      assert the_comment(r).attribution_mode == "personal"
    end

    test "the next comment starts from the host's default again", ctx do
      {:ok, view, _html} = mount_host(ctx, "on")
      open_composer(view)
      view |> composer() |> render_change(%{"post_as_project" => "on", "comment" => "one"})
      view |> composer() |> render_submit(%{"comment" => "one"})

      open_composer(view)

      refute has_element?(view, @box <> "[checked]")
    end

    test "Cancel forgets the choice", ctx do
      {:ok, view, _html} = mount_host(ctx, "on")
      open_composer(view)
      view |> composer() |> render_change(%{"post_as_project" => "on", "comment" => "one"})

      view |> with_target(@thread) |> render_click("cancel_new_comment", %{})
      open_composer(view)

      refute has_element?(view, @box <> "[checked]")
    end
  end

  describe "the host's verify" do
    test "is not asked again for each keystroke", ctx do
      Process.register(self(), :project_voice_test)
      {:ok, view, _html} = mount_host(ctx, "counts")
      open_composer(view)
      flush_verify_calls()

      for text <- ["a", "ab", "abc"] do
        view |> composer() |> render_change(%{"comment" => text})
      end

      refute_received {:verify_called, _}
    end

    test "is asked again at Post", %{user: user} = ctx do
      Process.register(self(), :project_voice_test)
      {:ok, view, _html} = mount_host(ctx, "counts")
      open_composer(view)
      view |> composer() |> render_change(%{"post_as_project" => "on", "comment" => "a"})
      flush_verify_calls()

      view |> composer() |> render_submit(%{"comment" => "a"})

      assert_received {:verify_called, uuid}
      assert uuid == user.uuid
    end

    for failure <- ["raises", "exits"] do
      test "one that #{failure} offers no box and leaves the page up", %{r: r} = ctx do
        log =
          capture_log(fn ->
            {:ok, view, _html} = mount_host(ctx, unquote(failure))
            open_composer(view)

            refute has_element?(view, @box)

            # A crafted claim is asked about too, and answered "no".
            view
            |> with_target(@thread)
            |> render_submit("add_comment", %{"comment" => "hi", "post_as_project" => "on"})

            assert render(view) =~ "hi"
          end)

        assert the_comment(r).attribution_mode == "personal"
        assert log =~ "project_attribution verify"
        refute log =~ "host bug"
      end
    end
  end

  defp flush_verify_calls do
    receive do
      {:verify_called, _} -> flush_verify_calls()
    after
      0 -> :ok
    end
  end
end
