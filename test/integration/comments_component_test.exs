defmodule PhoenixKitComments.Web.CommentsComponentTest do
  @moduledoc """
  The embedded component, driven through a real host page.

  Everything here was found by review rather than by a test, because the
  component had no host to be driven from. Each test states the behaviour a
  host depends on, not the implementation that currently provides it.
  """
  use PhoenixKitComments.LiveCase

  alias PhoenixKitComments.Comment
  alias PhoenixKitComments.Web.CommentsComponent

  setup do
    PhoenixKit.Settings.update_boolean_setting_with_module("comments_enabled", true, "comments")

    on_exit(fn ->
      PhoenixKit.Settings.update_boolean_setting_with_module("comments_enabled", true, "comments")
    end)

    user = user_fixture()

    %{user: user, scope: fake_scope(user: user), resource_uuid: Ecto.UUID.generate()}
  end

  defp host_path(resource_uuid, opts \\ []) do
    case Keyword.get(opts, :decoration_keys) do
      nil -> "/en/test/thread/#{resource_uuid}"
      keys -> "/en/test/thread/#{resource_uuid}?decoration_keys=#{Enum.join(keys, ",")}"
    end
  end

  defp comments_for(resource_uuid) do
    PhoenixKitComments.list_comments("test_resource", resource_uuid)
  end

  # The composer is rendered behind the "Write comment" button, so every
  # posting test has to open it the way a person does.
  defp post_comment(view, params) do
    # Clicked through the ELEMENT, not `render_click(view, ...)`: these are
    # the component's events, and only the element carries the `phx-target`
    # that routes them there.
    view |> element("button[phx-click='open_composer']") |> render_click()

    view
    |> element("form[phx-submit='add_comment']")
    |> render_submit(params)
  end

  # The boss, 2026-11-01: a new comment shows up next to the box it was
  # written in — a box on top lists the newest first, a box at the bottom
  # the oldest first; replies keep the order they were written in.
  describe "the order follows the box" do
    defp roots_in_order(html, uuids) do
      uuids
      |> Enum.map(fn uuid -> {uuid, :binary.match(html, ~s(data-comment-uuid="#{uuid}"))} end)
      |> Enum.sort_by(fn {_uuid, {pos, _}} -> pos end)
      |> Enum.map(&elem(&1, 0))
    end

    defp two_comments(user, resource_uuid) do
      {:ok, first} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "first"
        })

      {:ok, second} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "second"
        })

      {first, second}
    end

    test "a box on top lists the newest first", %{
      conn: conn,
      scope: scope,
      user: user,
      resource_uuid: r
    } do
      {first, second} = two_comments(user, r)
      {:ok, _view, html} = conn |> put_test_scope(scope) |> live(host_path(r))
      assert roots_in_order(html, [first.uuid, second.uuid]) == [second.uuid, first.uuid]
      refute html =~ "PhoenixKitCommentsStickToBottom"
    end

    test "a box at the bottom lists the oldest first and follows the newest",
         %{conn: conn, scope: scope, user: user, resource_uuid: r} do
      {first, second} = two_comments(user, r)

      {:ok, _view, html} =
        conn |> put_test_scope(scope) |> live(host_path(r) <> "?composer=bottom")

      assert roots_in_order(html, [first.uuid, second.uuid]) == [first.uuid, second.uuid]
      assert html =~ "PhoenixKitCommentsStickToBottom"
    end

    test "replies keep the order they were written in, under the newest-first roots",
         %{conn: conn, scope: scope, user: user, resource_uuid: r} do
      {first, _second} = two_comments(user, r)

      replies =
        for text <- ~w(r1 r2) do
          {:ok, c} =
            PhoenixKitComments.create_comment("test_resource", r, user.uuid, %{
              content: text,
              parent_uuid: first.uuid
            })

          c.uuid
        end

      {:ok, _view, html} = conn |> put_test_scope(scope) |> live(host_path(r))
      assert roots_in_order(html, replies) == replies
    end

    # The list is stored turned round; a host moving the box later used to
    # keep the old order under a scroll hook that assumed the new one.
    test "a box moved while the thread is open turns the list round with it",
         %{conn: conn, scope: scope, user: user, resource_uuid: r} do
      {first, second} = two_comments(user, r)
      {:ok, view, _html} = conn |> put_test_scope(scope) |> live(host_path(r))

      html = render_click(view, "host_composer", %{"position" => "bottom"})

      assert roots_in_order(html, [first.uuid, second.uuid]) == [first.uuid, second.uuid]
      assert html =~ "PhoenixKitCommentsStickToBottom"
    end

    test "the order can be fixed whatever the box" do
      assert CommentsComponent.effective_order(%{order: :oldest_first, composer_position: :top}) ==
               :oldest_first

      assert CommentsComponent.effective_order(%{order: :auto, composer_position: :both}) ==
               :newest_first
    end
  end

  # The boss's third list, 2026-11-02.
  describe "the thread's small things" do
    # Hidden is not refused: the event can be sent without the button.
    test "a reaction sent where the host turned reactions off changes nothing",
         %{conn: conn, scope: scope, user: user, resource_uuid: r} do
      {:ok, c} =
        PhoenixKitComments.create_comment("test_resource", r, user.uuid, %{content: "x"})

      {:ok, view, html} = conn |> put_test_scope(scope) |> live(host_path(r) <> "?likes=off")
      refute html =~ ~s(phx-click="toggle_like")

      for event <- ~w(toggle_like toggle_dislike) do
        view |> with_target("#first-thread > div") |> render_click(event, %{"id" => c.uuid})
      end

      reloaded = Repo.get!(Comment, c.uuid)
      assert {reloaded.like_count, reloaded.dislike_count} == {0, 0}
    end

    test "an empty thread has no 'No comments yet' line", %{
      conn: conn,
      scope: scope,
      resource_uuid: r
    } do
      {:ok, _view, html} = conn |> put_test_scope(scope) |> live(host_path(r))
      refute html =~ "No comments yet"
    end

    test "a person's comment shows their face, not the project's buildings",
         %{conn: conn, scope: scope, resource_uuid: r} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(r))
      post_comment(view, %{"comment" => "hello"})
      html = render(view)
      assert html =~ "hello"
      refute html =~ "hero-building-office-2"
    end

    test "a success is a toast that leaves by itself, with no close cross",
         %{conn: conn, scope: scope, resource_uuid: r} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(r))
      post_comment(view, %{"comment" => "hello"})

      toast = view |> element("[data-notice-kind=info]") |> render()
      assert toast =~ "toast"
      assert toast =~ "pk-comments-toast"
      assert toast =~ "Comment added"
      refute toast =~ "hero-x-mark"
    end

    # A second success is a new toast (its own id), so its fade plays again.
    test "a second success is a new toast", %{conn: conn, scope: scope, resource_uuid: r} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(r))
      post_comment(view, %{"comment" => "one"})

      [first] =
        Regex.run(~r/id="(pk-comments-toast-[^"]+)"/, render(view), capture: :all_but_first)

      post_comment(view, %{"comment" => "two"})

      [second] =
        Regex.run(~r/id="(pk-comments-toast-[^"]+)"/, render(view), capture: :all_but_first)

      refute first == second
    end

    test "a comment's time is kept current in the browser",
         %{conn: conn, scope: scope, user: user, resource_uuid: r} do
      {:ok, c} =
        PhoenixKitComments.create_comment("test_resource", r, user.uuid, %{content: "x"})

      {:ok, _view, html} = conn |> put_test_scope(scope) |> live(host_path(r))
      assert html =~ ~s(id="pk-comment-time-test-thread-#{c.uuid}")

      assert html =~
               ~r/<time[^>]*id="pk-comment-time-test-thread-#{c.uuid}"[^>]*phx-hook="TimeAgo"/
    end

    test "a reply sits under its parent's hover group, not inside it",
         %{conn: conn, scope: scope, user: user, resource_uuid: r} do
      {:ok, parent} =
        PhoenixKitComments.create_comment("test_resource", r, user.uuid, %{content: "parent"})

      {:ok, reply} =
        PhoenixKitComments.create_comment("test_resource", r, user.uuid, %{
          content: "reply",
          parent_uuid: parent.uuid
        })

      {:ok, view, _html} = conn |> put_test_scope(scope) |> live(host_path(r))

      refute has_element?(
               view,
               ~s([data-comment-uuid="#{parent.uuid}"] .group\\/comment [data-comment-uuid="#{reply.uuid}"])
             )
    end
  end

  describe "composer_start_open" do
    # Max, 2026-11-24: the editor was not there until the box was clicked.
    test "the editor is there from the first render, and back after a post",
         %{conn: conn, scope: scope, resource_uuid: r} do
      {:ok, view, html} = live(put_test_scope(conn, scope), "/en/test/thread/#{r}?open=1")

      assert html =~ ~s(phx-submit="add_comment")
      refute html =~ ~s(phx-click="open_composer")

      view |> element("form[phx-submit='add_comment']") |> render_submit(%{"comment" => "first"})

      html = render(view)
      assert html =~ "first"
      assert html =~ ~s(phx-submit="add_comment")
    end

    # A CID starts again at 1 in every LiveView: a host page and a popup
    # LiveView over it each had `comment-composer-1-top`, and the browser
    # kept one of the two forms (the task popup's editor never showed).
    test "the composer's ids come from the component id, not its CID",
         %{conn: conn, scope: scope, resource_uuid: r} do
      {:ok, _view, html} = live(put_test_scope(conn, scope), "/en/test/thread/#{r}?open=1")
      assert html =~ ~s(id="comment-composer-test-thread-top")
      assert html =~ ~s(id="comment-paste-test-thread-top")
    end

    test "a post leaves an empty box: the textarea is a new element", %{
      conn: conn,
      scope: scope,
      resource_uuid: r
    } do
      # The plain textarea (the rich editor's own test is in leaf_mentions_test).
      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_rich_text",
        false,
        "comments"
      )

      {:ok, view, html} = live(put_test_scope(conn, scope), "/en/test/thread/#{r}?open=1")
      [_, before] = Regex.run(~r/<textarea[^>]*name="comment"[^>]*id="([^"]+)"/s, html)

      view |> element("form[phx-submit='add_comment']") |> render_submit(%{"comment" => "first"})

      html = render(view)
      [_, after_id] = Regex.run(~r/<textarea[^>]*name="comment"[^>]*id="([^"]+)"/s, html)
      assert before != after_id
      assert html =~ ~r/<textarea[^>]*id="#{after_id}"[^>]*>\s*<\/textarea>/
    end

    test "an always-open editor has no Cancel button (it only emptied the box)",
         %{conn: conn, scope: scope, resource_uuid: r} do
      {:ok, _view, html} = live(put_test_scope(conn, scope), "/en/test/thread/#{r}?open=1")
      refute html =~ ~s(phx-click="cancel_new_comment")

      # A box opened by a click still has it.
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(r))
      html = view |> element("button[phx-click='open_composer']") |> render_click()
      assert html =~ ~s(phx-click="cancel_new_comment")
      # It discards the text: "Cancel", not "Hide" (Max, 2026-11-26).
      assert view |> element("button[phx-click='cancel_new_comment']") |> render() =~ "Cancel"
      refute view |> element("button[phx-click='cancel_new_comment']") |> render() =~ "Hide"
    end

    test "without it, the box opens on a click as before", %{
      conn: conn,
      scope: scope,
      resource_uuid: r
    } do
      {:ok, _view, html} = live(put_test_scope(conn, scope), host_path(r))
      assert html =~ ~s(phx-click="open_composer")
    end
  end

  describe "the module kill switch" do
    test "an explicit enabled host attr still respects the module switch",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      Phoenix.LiveView.send_update(view.pid, CommentsComponent, id: "test-thread", enabled: true)
      render(view)

      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_enabled",
        false,
        "comments"
      )

      post_comment(view, %{"comment" => "after the switch"})

      assert comments_for(resource_uuid) == []
    end

    test "stops writes from a thread that was already open when it was flipped",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      # Posting works while the module is on.
      post_comment(view, %{"comment" => "before the switch"})

      assert length(comments_for(resource_uuid)) == 1

      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_enabled",
        false,
        "comments"
      )

      # No remount, and no parent re-render either. This is the case the
      # write gate exists for and the one an assign cannot see: a
      # `phx-submit` goes straight to the component's `handle_event`, so
      # `update/2` never runs and `:enabled` still holds whatever it held
      # when the page was rendered. The answer has to be asked at write
      # time, which is why the refusal lives in the create funnel.
      post_comment(view, %{"comment" => "after the switch"})

      assert length(comments_for(resource_uuid)) == 1
    end
  end

  describe "client-supplied metadata" do
    test "cannot claim a decoration link the host declared",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      victim_record = Ecto.UUID.generate()

      {:ok, view, _html} =
        live(
          put_test_scope(conn, scope),
          host_path(resource_uuid, decoration_keys: ["annotation_uuid"])
        )

      post_comment(view, %{
        "comment" => "nice shot",
        "metadata" => %{"annotation_uuid" => victim_record}
      })

      [comment] = comments_for(resource_uuid)

      # The link between a comment and one of the host's records is the
      # host's to make, server-side. A client that can claim it can rename
      # a record it has no rights to, through a `send_update` the host
      # cannot tell from a legitimate one.
      refute Map.has_key?(comment.metadata || %{}, "annotation_uuid")
    end

    test "is dropped even when nothing is decorated yet",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      # The registry is built from data: core's `build_comment_decorations/1`
      # returns `%{}` until an annotation has a title. Keying the drop on the
      # registry alone therefore left the door open on exactly the pages
      # where there was nothing to see yet — and the forged link only
      # surfaces later, once a title appears.
      {:ok, view, _html} =
        live(
          put_test_scope(conn, scope),
          host_path(resource_uuid, decoration_keys: ["annotation_uuid"])
        )

      post_comment(view, %{
        "comment" => "planted",
        "metadata" => %{"annotation_uuid" => Ecto.UUID.generate()}
      })

      [comment] = comments_for(resource_uuid)
      refute Map.has_key?(comment.metadata || %{}, "annotation_uuid")
    end

    test "still carries the host's own extras through", %{
      conn: conn,
      scope: scope,
      resource_uuid: resource_uuid
    } do
      {:ok, view, _html} =
        live(
          put_test_scope(conn, scope),
          host_path(resource_uuid, decoration_keys: ["annotation_uuid"])
        )

      post_comment(view, %{
        "comment" => "with extras",
        "metadata" => %{"box_color" => "#ff5555"}
      })

      [comment] = comments_for(resource_uuid)

      # `:form_extras` is a documented feature. The drop must be surgical:
      # decoration keys only, not "client metadata is untrusted, discard it".
      assert comment.metadata["box_color"] == "#ff5555"
    end
  end

  describe "the audit trail from an embedded thread" do
    test "an edit records who made it", %{
      conn: conn,
      scope: scope,
      user: user,
      resource_uuid: resource_uuid
    } do
      {:ok, comment} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "original"
        })

      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => "edited"})

      assert Repo.get!(Comment, comment.uuid).content == "edited"

      # The admin page has always passed the actor through; this path — the
      # one ordinary users take — logged "a comment was edited" with nobody
      # attached, which is the one question an audit row is asked.
      assert_activity_logged("comments.comment_updated",
        resource_uuid: comment.uuid,
        actor_uuid: user.uuid
      )
    end

    test "a delete records who made it", %{
      conn: conn,
      scope: scope,
      user: user,
      resource_uuid: resource_uuid
    } do
      {:ok, comment} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "to be deleted"
        })

      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> element("button[phx-click='delete_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      assert Repo.get!(Comment, comment.uuid).status == "deleted"

      assert_activity_logged("comments.comment_deleted",
        resource_uuid: comment.uuid,
        actor_uuid: user.uuid
      )
    end
  end

  # Socket-level on purpose. The picker never renders for a logged-out
  # viewer, so the host page cannot show the difference between "refused"
  # and "searched" — and letting the unguarded path run would put a real
  # request to api.giphy.com in the suite, which is the very thing being
  # prevented.
  defp anonymous_socket do
    %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        # The host said nothing, so the module's own switch decides; it is
        # on for this suite.
        host_enabled: nil,
        can_post?: false,
        giphy_query: "",
        giphy_searching?: false
      }
    }
  end

  # `PhoenixKitCommentsPasteFiles` (priv/static/assets/phoenix_kit_comments.js)
  # takes a paste with files and no text, and either hands the files to the
  # composer's `:attachment` upload or pushes `paste_refused`. LiveViewTest
  # runs no browser JS, so these drive the two server ends of that hook —
  # the wrapper it reads, the upload it feeds, the refusal it pushes — across
  # every shape a paste arrives in and every rule it meets.
  describe "a pasted file" do
    setup do
      on_exit(fn ->
        set_attachments(false)
        PhoenixKit.Settings.update_setting("comments_max_attachments", "4")
        PhoenixKit.Settings.update_setting("comments_attachment_max_size_mb", "20")
      end)

      :ok
    end

    defp set_attachments(on?) do
      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_attachments_enabled",
        on?,
        "comments"
      )
    end

    defp open_composer(conn, scope, resource_uuid) do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      view |> element("button[phx-click='open_composer']") |> render_click()
      view
    end

    defp open_edit(conn, scope, user, resource_uuid) do
      {:ok, comment} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "original"
        })

      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      {view, comment}
    end

    defp paste_refused(view, wrapper, payload) do
      view |> element(wrapper) |> render_hook("paste_refused", payload)
    end

    defp pasted(name, type, bytes) do
      %{name: name, content: :binary.copy("x", bytes), type: type}
    end

    defp upload_pasted(view, files) do
      input = file_input(view, "form[phx-submit='add_comment']", :attachment, files)
      render_upload(input, hd(files).name)
      render(view)
    end

    @composer_wrapper ~s(form[phx-submit='add_comment'] [phx-hook="PhoenixKitCommentsPasteFiles"])
    @edit_wrapper ~s(form[phx-submit='save_edit'] [phx-hook="PhoenixKitCommentsPasteFiles"])

    test "the hook wraps the editor only once the composer is open",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      refute has_element?(view, ~s([phx-hook="PhoenixKitCommentsPasteFiles"]))

      view |> element("button[phx-click='open_composer']") |> render_click()
      assert has_element?(view, @composer_wrapper)
    end

    # The drop hint the hook shows while a file is dragged over the composer
    # says what a drop will do, so it must agree with the setting too.
    for {on?, text} <- [{true, "Drop files to attach"}, {false, "Attachments are disabled"}] do
      test "with attachments #{if on?, do: "on", else: "off"} the drop hint reads #{inspect(text)}",
           %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
        set_attachments(unquote(on?))
        view = open_composer(conn, scope, resource_uuid)

        assert view
               |> element(
                 ~s(form[phx-submit='add_comment'] [phx-hook="PhoenixKitCommentsPasteFiles"] [data-drop-hint].hidden)
               )
               |> render() =~ unquote(text)
      end
    end

    # The hook's whole decision is `data-attachments`: "true" uploads into
    # the form's file input, anything else refuses. Both must agree with the
    # setting, and the input must exist exactly when it says "true".
    for {on?, attr} <- [{true, "true"}, {false, "false"}] do
      test "with attachments #{if on?, do: "on", else: "off"} the composer says #{attr} and the input agrees",
           %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
        set_attachments(unquote(on?))
        view = open_composer(conn, scope, resource_uuid)

        assert has_element?(
                 view,
                 ~s(form[phx-submit='add_comment'] [phx-hook="PhoenixKitCommentsPasteFiles"][data-attachments="#{unquote(attr)}"][data-refuse="attachments_off"][data-upload-name="attachment"])
               )

        assert has_element?(
                 view,
                 ~s(form[phx-submit='add_comment'] input[type="file"][name="attachment"])
               ) ==
                 unquote(on?)
      end

      test "with attachments #{if on?, do: "on", else: "off"} an edit refuses pasted files",
           %{conn: conn, scope: scope, user: user, resource_uuid: resource_uuid} do
        set_attachments(unquote(on?))
        {view, _comment} = open_edit(conn, scope, user, resource_uuid)

        assert has_element?(
                 view,
                 ~s(form[phx-submit='save_edit'] [phx-hook="PhoenixKitCommentsPasteFiles"][data-attachments="false"][data-refuse="editing"])
               )

        refute has_element?(view, ~s(form[phx-submit='save_edit'] input[type="file"]))
      end
    end

    # A component's flash never reaches the page (LiveView copies it to the
    # parent only on push_navigate/push_patch), so a refusal is shown in the
    # form itself — asserted on the rendered page, where a person sees it.
    for {reason, message} <- [
          {"attachments_off", "Files can't be attached to comments here."},
          {"attach_failed", "The pasted file could not be attached. Try the attach button."}
        ] do
      test "the #{reason} refusal is shown in the composer",
           %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
        view = open_composer(conn, scope, resource_uuid)
        paste_refused(view, @composer_wrapper, %{"reason" => unquote(reason)})

        assert view |> element("[data-notice=composer]") |> render() =~
                 html_escape(unquote(message))

        assert comments_for(resource_uuid) == []
      end
    end

    test "an editing refusal is shown in the edit form, not the composer",
         %{conn: conn, scope: scope, user: user, resource_uuid: resource_uuid} do
      {view, comment} = open_edit(conn, scope, user, resource_uuid)
      paste_refused(view, @edit_wrapper, %{"reason" => "editing"})

      assert view
             |> element("form[phx-submit='save_edit'] [data-notice=edit]")
             |> render() =~
               html_escape(
                 "Files can't be added while editing a comment. Add them to a new comment."
               )

      assert Repo.get!(Comment, comment.uuid).content == "original"

      view |> element("button[phx-click='cancel_edit']") |> render_click()
      refute has_element?(view, "[data-notice]")
    end

    test "a refusal with no reason is the generic one, not a crash",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      view = open_composer(conn, scope, resource_uuid)
      paste_refused(view, @composer_wrapper, %{})

      assert render(view) =~ html_escape("Files can't be attached to comments here.")
    end

    # A notice lasts until the next action in the thread; typing is not
    # one (an error stays while it is being corrected).
    test "typing keeps the refusal, its dismiss button clears it",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      view = open_composer(conn, scope, resource_uuid)
      paste_refused(view, @composer_wrapper, %{"reason" => "attachments_off"})
      assert has_element?(view, "[data-notice=composer]")

      view
      |> element("form[phx-submit='add_comment']")
      |> render_change(%{"comment" => "never mind"})

      assert has_element?(view, "[data-notice=composer]")

      view
      |> element("[data-notice=composer] button[phx-click='dismiss_notice']")
      |> render_click()

      refute has_element?(view, "[data-notice]")
    end

    # What the hook hands over, through the input it targets. Every shape a
    # paste can carry meets the same rules as the attach button.
    test "one pasted image is staged as an attachment",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      set_attachments(true)
      view = open_composer(conn, scope, resource_uuid)

      html = upload_pasted(view, [pasted("pasted-2026-10-29T10-00-00.png", "image/png", 100)])

      assert html =~ "pasted-2026-10-29T10-00-00.png"
      refute html =~ "File type not allowed"
      assert comments_for(resource_uuid) == []
    end

    test "cancelling a reply discards its staged files before the next composer opens",
         %{conn: conn, scope: scope, user: user, resource_uuid: resource_uuid} do
      set_attachments(true)

      {:ok, parent} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "parent"
        })

      {:ok, view, _} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> element("button[phx-click='reply_to'][phx-value-id='#{parent.uuid}']")
      |> render_click()

      assert upload_pasted(view, [pasted("private.pdf", "application/pdf", 100)]) =~ "private.pdf"
      view |> element("button[phx-click='cancel_new_comment']", "Cancel") |> render_click()
      view |> element("button[phx-click='open_composer']") |> render_click()
      refute render(view) =~ "private.pdf"
    end

    test "Reply takes the typed draft into the reply box, with its files",
         %{conn: conn, scope: scope, user: user, resource_uuid: resource_uuid} do
      set_attachments(true)

      # The submit stores through core's default local bucket, whose endpoint
      # is this repo's priv/media; remove what the test writes there (only
      # entries that were not there before) so the suite leaves no litter.
      media_root = Path.expand("priv/media")
      before = if File.dir?(media_root), do: File.ls!(media_root), else: []

      on_exit(fn ->
        if File.dir?(media_root) do
          (File.ls!(media_root) -- before)
          |> Enum.each(&File.rm_rf!(Path.join(media_root, &1)))
        end
      end)

      {:ok, parent} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "parent"
        })

      view = open_composer(conn, scope, resource_uuid)

      view
      |> element("form[phx-submit='add_comment']")
      |> render_change(%{"comment" => "half-written thought"})

      # A staged file moves with the draft too: the reply click must not
      # cancel the upload entries (the old handler cleared the text only,
      # and the files reappeared under the reply without the words). A PDF:
      # no image variants are generated for the fake bytes in the test env.
      assert upload_pasted(view, [pasted("draft-file.pdf", "application/pdf", 100)]) =~
               "draft-file.pdf"

      html =
        view
        |> element("button[phx-click='reply_to'][phx-value-id='#{parent.uuid}']")
        |> render_click()

      assert html =~ "half-written thought"
      assert html =~ "draft-file.pdf"

      view
      |> element("form[phx-submit='add_comment']")
      |> render_submit(%{})

      assert [_root, reply] = comments_for(resource_uuid) |> Enum.sort_by(& &1.depth)
      assert reply.parent_uuid == parent.uuid
      assert reply.content =~ "half-written thought"
      # The staged file came with the draft into the reply, not just the text.
      assert [_] = PhoenixKitComments.list_comment_media(reply.uuid)
    end

    test "the draft follows a switch to another reply; Cancel discards it",
         %{conn: conn, scope: scope, user: user, resource_uuid: resource_uuid} do
      {:ok, first} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "first"
        })

      {:ok, second} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "second"
        })

      {:ok, view, _} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      reply = &"button[phx-click='reply_to'][phx-value-id='#{&1.uuid}']"

      view |> element(reply.(first)) |> render_click()

      view
      |> element("form[phx-submit='add_comment']")
      |> render_change(%{"comment" => "kept across moves"})

      assert view |> element(reply.(second)) |> render_click() =~ "kept across moves"

      # Cancel discards the draft as a whole, text with its files.
      view |> element("button[phx-click='cancel_new_comment']", "Cancel") |> render_click()

      refute view |> element("button[phx-click='open_composer']") |> render_click() =~
               "kept across moves"
    end

    test "several pasted files are staged together",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      set_attachments(true)
      view = open_composer(conn, scope, resource_uuid)

      html =
        upload_pasted(view, [
          pasted("pasted-a.png", "image/png", 100),
          pasted("pasted-a-2.jpg", "image/jpeg", 100),
          pasted("notes.pdf", "application/pdf", 100)
        ])

      for name <- ["pasted-a.png", "pasted-a-2.jpg", "notes.pdf"], do: assert(html =~ name)
      refute html =~ "Too many files"
    end

    test "a pasted file of a type comments do not take is refused by the upload",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      set_attachments(true)
      view = open_composer(conn, scope, resource_uuid)

      input =
        file_input(view, "form[phx-submit='add_comment']", :attachment, [
          pasted("setup.exe", "application/x-msdownload", 100)
        ])

      assert {:error, [[_ref, :not_accepted]]} = render_upload(input, "setup.exe")
    end

    # Max, 2026-11-27: "recording-….webm: File type not allowed". A clip a
    # browser sends with no type is judged by its name; office files too.
    test "an untyped recording and an office file are taken",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      set_attachments(true)
      view = open_composer(conn, scope, resource_uuid)

      input =
        file_input(view, "form[phx-submit='add_comment']", :attachment, [
          pasted("recording-2026-11-27-014127.webm", "", 100),
          pasted("budget.xlsx", "", 100)
        ])

      refute match?({:error, _}, render_upload(input, "recording-2026-11-27-014127.webm"))
      refute match?({:error, _}, render_upload(input, "budget.xlsx"))
    end

    test "more pasted files than the cap are refused",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      set_attachments(true)
      PhoenixKit.Settings.update_setting("comments_max_attachments", "2")
      view = open_composer(conn, scope, resource_uuid)

      input =
        file_input(view, "form[phx-submit='add_comment']", :attachment, [
          pasted("a.png", "image/png", 100),
          pasted("b.png", "image/png", 100),
          pasted("c.png", "image/png", 100)
        ])

      assert {:error, [[_ref, :too_many_files]]} = render_upload(input, "a.png")
    end

    test "a pasted file over the size cap is refused",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      set_attachments(true)
      PhoenixKit.Settings.update_setting("comments_attachment_max_size_mb", "1")
      view = open_composer(conn, scope, resource_uuid)

      input =
        file_input(view, "form[phx-submit='add_comment']", :attachment, [
          pasted("big.png", "image/png", 1_048_577)
        ])

      assert {:error, [[_ref, :too_large]]} = render_upload(input, "big.png")
    end

    # The text-side guard: an image the editor wrote INTO the text (a
    # browser still running the script from before the hook) — on a new
    # comment and on an edit alike.
    @inline "the wall ![](data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAE=)"

    test "an image written into a new comment's text is refused in words",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      post_comment(view, %{"comment" => @inline})

      assert comments_for(resource_uuid) == []

      assert render(view) =~
               html_escape(
                 "Images can't be pasted into the text. Paste the image again to attach it."
               )

      # The composer stays open; without the image it posts.
      view
      |> element("form[phx-submit='add_comment']")
      |> render_submit(%{"comment" => "the wall is 3420"})

      assert [_] = comments_for(resource_uuid)
    end

    test "an image written into an edit's text is refused, the comment unchanged",
         %{conn: conn, scope: scope, user: user, resource_uuid: resource_uuid} do
      {view, comment} = open_edit(conn, scope, user, resource_uuid)

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => @inline})

      assert Repo.get!(Comment, comment.uuid).content == "original"

      assert view |> element("[data-notice=edit]") |> render() =~
               html_escape(
                 "Files can't be added while editing a comment. Add them to a new comment."
               )
    end
  end

  defp html_escape(text),
    do: text |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

  describe "notices" do
    # A LiveComponent's flash reaches the page only when it navigates, and
    # this one never does: every message used to be put_flash'd into the
    # void. They render in the component now, where the person is looking,
    # and last until their next action in the thread.
    setup do
      on_exit(fn ->
        PhoenixKit.Settings.update_setting("comments_max_length", "10000")
        set_attachments(false)
      end)

      :ok
    end

    # The component's root element (the host wraps it in #first-thread), so
    # an event can be sent to the component without a button to click.
    @thread_target "#first-thread > div"

    defp notice_text(view, selector), do: view |> element(selector) |> render()

    defp others_comment(resource_uuid) do
      other = user_fixture()

      {:ok, comment} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, other.uuid, %{
          content: "not yours"
        })

      comment
    end

    test "an empty comment is refused in the composer, and the next action clears it",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      post_comment(view, %{"comment" => "   "})

      assert notice_text(view, "form[phx-submit='add_comment'] [data-notice=composer]") =~
               html_escape("Comment can't be empty")

      assert comments_for(resource_uuid) == []

      view |> element("button[phx-click='cancel_new_comment']") |> render_click()
      refute has_element?(view, "[data-notice]")
    end

    test "a comment over the length limit is refused in the composer",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      PhoenixKit.Settings.update_setting("comments_max_length", "10")
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      post_comment(view, %{"comment" => String.duplicate("a", 30)})

      assert notice_text(view, "[data-notice=composer]") =~ "Comment exceeds maximum length"
      assert comments_for(resource_uuid) == []
    end

    test "an edit over the length limit is refused in the edit form",
         %{conn: conn, scope: scope, user: user, resource_uuid: resource_uuid} do
      {:ok, comment} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "short"
        })

      PhoenixKit.Settings.update_setting("comments_max_length", "10")
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => String.duplicate("b", 30)})

      assert notice_text(view, "form[phx-submit='save_edit'] [data-notice=edit]") =~
               "Comment exceeds maximum length of 10 characters"

      assert Repo.get!(Comment, comment.uuid).content == "short"
    end

    test "editing someone else's comment is refused under that comment",
         %{conn: conn, user: user, resource_uuid: resource_uuid} do
      comment = others_comment(resource_uuid)
      scope = fake_scope(user: user, roles: ["User"], permissions: [])
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view |> with_target(@thread_target) |> render_click("edit_comment", %{"id" => comment.uuid})

      assert notice_text(view, "[data-comment-uuid='#{comment.uuid}'] [data-notice=comment]") =~
               html_escape("You don't have permission to edit this comment")
    end

    test "deleting someone else's comment is refused under that comment",
         %{conn: conn, user: user, resource_uuid: resource_uuid} do
      comment = others_comment(resource_uuid)
      scope = fake_scope(user: user, roles: ["User"], permissions: [])
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> with_target(@thread_target)
      |> render_click("delete_comment", %{"id" => comment.uuid})

      assert notice_text(view, "[data-comment-uuid='#{comment.uuid}'] [data-notice=comment]") =~
               html_escape("You don't have permission to delete this comment")

      assert Repo.get!(Comment, comment.uuid).status == "published"
    end

    test "a comment that is not in the thread is reported at the top of the thread",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> with_target(@thread_target)
      |> render_click("delete_comment", %{"id" => Ecto.UUID.generate()})

      assert notice_text(view, "[data-notice=thread]") =~ "Comment not found"
    end

    test "turned-off comments say so instead of doing nothing",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      view |> element("button[phx-click='open_composer']") |> render_click()

      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_enabled",
        false,
        "comments"
      )

      view |> element("form[phx-submit='add_comment']") |> render_submit(%{"comment" => "hi"})

      assert notice_text(view, "[data-notice=thread]") =~ "Comments are turned off here."
      assert comments_for(resource_uuid) == []
    end

    test "a successful post and delete are confirmed once, then go",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      post_comment(view, %{"comment" => "hello"})

      # On the new comment, where the eye is, not at the top of the thread.
      assert notice_text(view, "[data-notice=comment][data-notice-kind=info]") =~ "Comment added"

      [comment] = comments_for(resource_uuid)

      view
      |> element("button[phx-click='delete_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      assert render(view) =~ "Comment deleted"
      refute render(view) =~ "Comment added"

      view |> element("button[phx-click='open_composer']") |> render_click()
      refute has_element?(view, "[data-notice]")
    end

    test "a post while a file is still uploading waits, and the notice goes when it finishes",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      set_attachments(true)
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))
      view |> element("button[phx-click='open_composer']") |> render_click()

      input =
        file_input(view, "form[phx-submit='add_comment']", :attachment, [
          %{name: "a.png", content: :binary.copy("x", 2_000), type: "image/png"}
        ])

      render_upload(input, "a.png", 50)

      view |> element("form[phx-submit='add_comment']") |> render_submit(%{"comment" => "hi"})

      assert notice_text(view, "[data-notice=composer]") =~ "Wait for uploads to finish."
      assert comments_for(resource_uuid) == []

      render_upload(input, "a.png", 50)
      refute has_element?(view, "[data-notice]")
    end

    test "no put_flash is left in the component" do
      source = File.read!("lib/phoenix_kit_comments/web/comments_component.ex")
      refute source =~ ~r/^\s*[^#\s].*put_flash\(/m
    end
  end

  describe "two threads on one page" do
    # A host listing several records shows several threads. Each one's voice
    # recorder (core's `<.audio_recorder>`) must answer only its own Record
    # item and attach into its own composer: the toggle used to be a
    # window-wide event every recorder answered, so one click recorded in
    # both threads.
    setup %{conn: conn, scope: scope, resource_uuid: resource_uuid} do
      set_attachments(true)
      on_exit(fn -> set_attachments(false) end)

      {:ok, view, _html} =
        live(
          put_test_scope(conn, scope),
          host_path(resource_uuid) <> "?second_thread=#{Ecto.UUID.generate()}"
        )

      for thread <- ["#first-thread", "#second-thread"] do
        view |> element("#{thread} button[phx-click='open_composer']") |> render_click()
      end

      %{view: view}
    end

    @recorder ~s([phx-hook="AudioRecorder"])

    defp recorder_id(view, thread) do
      html = view |> element("#{thread} #{@recorder}") |> render()
      [_, id] = Regex.run(~r/id="([^"]+)"/, html)
      id
    end

    defp record_buttons(view, thread, recorder_id) do
      has_element?(
        view,
        "#{thread} button[phx-click*='phoenix_kit:audio_recorder_start'][phx-click*='\"to\":\"##{recorder_id}\"']"
      )
    end

    test "each thread's Record item starts its own recorder, nothing page-wide",
         %{view: view} do
      first = recorder_id(view, "#first-thread")
      second = recorder_id(view, "#second-thread")
      assert first != second
      # The second component has a colon in its id. The recorder command
      # must still resolve to that element with an unescaped #id selector.
      assert second =~ ~r/^[a-zA-Z][a-zA-Z0-9_-]*$/
      assert has_element?(view, "#second-thread ##{second}")

      # The Record menu item lives in the attach menu.
      for thread <- ["#first-thread", "#second-thread"] do
        view |> element("#{thread} button[phx-click='toggle_attach_menu']") |> render_click()
      end

      assert record_buttons(view, "#first-thread", first)
      refute record_buttons(view, "#first-thread", second)
      assert record_buttons(view, "#second-thread", second)
      refute record_buttons(view, "#second-thread", first)
      refute render(view) =~ "window.dispatchEvent"
    end

    test "the recorder has no button of its own and no upload of its own", %{view: view} do
      for thread <- ["#first-thread", "#second-thread"] do
        assert has_element?(view, "#{thread} #{@recorder}[data-start-button='false']")
        refute has_element?(view, "#{thread} #{@recorder} [data-recorder-start]")
        refute has_element?(view, "#{thread} #{@recorder}[data-upload-form]")
      end

      refute render(view) =~ "audio_recorder_audio-recorder"
    end

    # The clip is staged like a picked file and posted with the comment; a
    # button saying "Send" beside Post read as if the voice note went out.
    test "the recorder's finish button says it attaches, not sends", %{view: view} do
      for thread <- ["#first-thread", "#second-thread"] do
        assert has_element?(view, "#{thread} [data-recorder-send]", "Attach recording")
        refute has_element?(view, "#{thread} [data-recorder-send]", "Send")
        assert has_element?(view, "#{thread} [data-recorder-state='preparing']", "Attaching…")
      end
    end

    test "each recorder hands its clip to the file input of its own form", %{view: view} do
      for thread <- ["#first-thread", "#second-thread"] do
        input =
          view
          |> element(
            "#{thread} form[phx-submit='add_comment'] input[type='file'][name='attachment']"
          )
          |> render()

        [_, ref] = Regex.run(~r/id="([^"]+)"/, input)

        assert has_element?(
                 view,
                 "#{thread} form[phx-submit='add_comment'] " <>
                   "#{@recorder}[data-upload-name='attachment'][data-upload-ref='#{ref}']"
               )
      end
    end

    test "a recorder's problem shows in its own thread's composer, translated",
         %{view: view} do
      view
      |> element("#first-thread #{@recorder}")
      |> render_hook("recorder_error", %{"reason" => "denied"})

      assert has_element?(view, "#first-thread", "Microphone access was refused")
      refute has_element?(view, "#second-thread", "Microphone access was refused")
    end
  end

  describe "the giphy picker" do
    test "a logged-out viewer cannot spend the host's Giphy quota" do
      assert {:noreply, socket} =
               CommentsComponent.handle_event(
                 "giphy_search",
                 %{"value" => "cats"},
                 anonymous_socket()
               )

      # Nothing started: no query recorded, no in-flight flag. The markup is
      # not the control — the component's cid is addressable by anyone who
      # can see the page, so an anonymous visitor could drive outbound calls
      # with query strings of their choosing against the host's quota.
      assert socket.assigns.giphy_query == ""
      refute socket.assigns.giphy_searching?
    end
  end

  describe "malformed payloads" do
    test "a non-binary edit body does not kill the host LiveView",
         %{conn: conn, scope: scope, user: user, resource_uuid: resource_uuid} do
      {:ok, comment} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "original"
        })

      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      # `content[x]=y` arrives as a map. The create path was hardened against
      # exactly this shape; the edit path reached String.trim/1 with it.
      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => %{"x" => "y"}})

      assert Repo.get!(Comment, comment.uuid).content == "original"
      assert render(view) =~ "original"
    end
  end

  describe "a refused edit" do
    test "leaves what was typed in the box",
         %{conn: conn, scope: scope, user: user, resource_uuid: resource_uuid} do
      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_rich_text",
        false,
        "comments"
      )

      on_exit(fn ->
        PhoenixKit.Settings.update_boolean_setting_with_module(
          "comments_rich_text",
          true,
          "comments"
        )
      end)

      {:ok, comment} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "stored words"
        })

      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      typed = "typed at length " <> String.duplicate("x", 10_000)

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => typed})

      assert has_element?(view, "[data-notice=edit]")
      assert view |> element("textarea[name=content]") |> render() =~ "typed at length"
      assert Repo.get!(Comment, comment.uuid).content == "stored words"
    end
  end

  describe "an edit under Require Moderation" do
    setup %{user: user, resource_uuid: resource_uuid} do
      {:ok, comment} =
        PhoenixKitComments.create_comment("test_resource", resource_uuid, user.uuid, %{
          content: "approved words"
        })

      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_moderation",
        true,
        "comments"
      )

      on_exit(fn ->
        PhoenixKit.Settings.update_boolean_setting_with_module(
          "comments_moderation",
          false,
          "comments"
        )
      end)

      %{comment: comment}
    end

    defp save_edit(conn, scope, resource_uuid, comment, text) do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => text})

      view
    end

    test "an author's changed text goes back to pending, and the author is told",
         %{conn: conn, user: user, resource_uuid: resource_uuid, comment: comment} do
      author = fake_scope(user: user, roles: ["User"], permissions: [])
      view = save_edit(conn, author, resource_uuid, comment, "rewritten after approval")

      stored = Repo.get!(Comment, comment.uuid)
      assert stored.status == "pending"
      assert stored.content == "rewritten after approval"
      assert notice_text(view, "[data-notice=comment]") =~ "Your edit is waiting for approval"
    end

    # The notice says others don't see it; the author still does, marked as
    # waiting, the way their own new comment waiting for approval shows.
    test "the author keeps seeing their pending edit, marked; others see nothing",
         %{conn: conn, user: user, resource_uuid: resource_uuid, comment: comment} do
      author = fake_scope(user: user, roles: ["User"], permissions: [])
      view = save_edit(conn, author, resource_uuid, comment, "rewritten after approval")

      html = render(view)
      assert html =~ "rewritten after approval"
      assert has_element?(view, "[data-comment-uuid='#{comment.uuid}'] [data-awaiting-approval]")

      other = fake_scope(user: user_fixture(), roles: ["User"], permissions: [])
      {:ok, other_view, other_html} = live(put_test_scope(conn, other), host_path(resource_uuid))
      refute other_html =~ "rewritten after approval"
      refute other_html =~ "approved words"
      refute has_element?(other_view, "[data-awaiting-approval]")
    end

    test "the author's own new comment waiting for approval shows to them, marked",
         %{conn: conn, user: user, resource_uuid: resource_uuid} do
      author = fake_scope(user: user, roles: ["User"], permissions: [])
      {:ok, view, _html} = live(put_test_scope(conn, author), host_path(resource_uuid))
      post_comment(view, %{"comment" => "fresh and unapproved"})

      [pending] = Enum.filter(comments_for(resource_uuid), &(&1.status == "pending"))
      assert render(view) =~ "fresh and unapproved"
      assert has_element?(view, "[data-comment-uuid='#{pending.uuid}'] [data-awaiting-approval]")
      # No reply or reaction on a comment nobody else can see yet.
      refute has_element?(view, "button[phx-click='reply_to'][phx-value-id='#{pending.uuid}']")

      # Reloaded, it is still there for its author.
      {:ok, _view, reloaded} = live(put_test_scope(conn, author), host_path(resource_uuid))
      assert reloaded =~ "fresh and unapproved"
    end

    test "the author can edit their pending comment again, and it stays pending",
         %{conn: conn, user: user, resource_uuid: resource_uuid, comment: comment} do
      author = fake_scope(user: user, roles: ["User"], permissions: [])
      view = save_edit(conn, author, resource_uuid, comment, "first rewrite")

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => "second rewrite"})

      assert %{status: "pending", content: "second rewrite"} = Repo.get!(Comment, comment.uuid)
      assert render(view) =~ "second rewrite"
    end

    test "a moderator's edit stays published",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid, comment: comment} do
      save_edit(conn, scope, resource_uuid, comment, "fixed a typo")

      assert %{status: "published", content: "fixed a typo"} = Repo.get!(Comment, comment.uuid)
    end

    test "saving the same text changes nothing",
         %{conn: conn, user: user, resource_uuid: resource_uuid, comment: comment} do
      author = fake_scope(user: user, roles: ["User"], permissions: [])
      save_edit(conn, author, resource_uuid, comment, "approved words")

      assert Repo.get!(Comment, comment.uuid).status == "published"
    end

    test "an edit racing an approval is saved, and waits for approval again",
         %{conn: conn, user: user, resource_uuid: resource_uuid, comment: comment} do
      author = fake_scope(user: user, roles: ["User"], permissions: [])
      view = save_edit(conn, author, resource_uuid, comment, "first rewrite")

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      between_read_and_write(fn ->
        {:ok, %{status: "published"}} = PhoenixKitComments.approve_comment(comment)
      end)

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => "second rewrite"})

      assert_received :raced
      assert %{status: "pending", content: "second rewrite"} = Repo.get!(Comment, comment.uuid)
      assert notice_text(view, "[data-notice=comment]") =~ "Your edit is waiting for approval"
    end

    test "an edit racing a hide writes nothing, whoever edits",
         %{conn: conn, scope: scope, resource_uuid: resource_uuid, comment: comment} do
      {:ok, view, _html} = live(put_test_scope(conn, scope), host_path(resource_uuid))

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      between_read_and_write(fn -> {:ok, _} = PhoenixKitComments.hide_comment(comment) end)

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => "too late"})

      assert_received :raced
      assert %{status: "hidden", content: "approved words"} = Repo.get!(Comment, comment.uuid)
      assert render(view) =~ "This comment is no longer available."
    end

    test "an author's edit racing a hide writes neither text nor status",
         %{conn: conn, user: user, resource_uuid: resource_uuid, comment: comment} do
      # The plain-author branch carries status: "pending" in the attrs (the
      # moderator branch in the test above carries none), so the refusal must
      # stop a STATUS write as well as a text write on the hidden row.
      author = fake_scope(user: user, roles: ["User"], permissions: [])
      {:ok, view, _html} = live(put_test_scope(conn, author), host_path(resource_uuid))

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      between_read_and_write(fn -> {:ok, _} = PhoenixKitComments.hide_comment(comment) end)

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => "too late"})

      assert_received :raced
      assert %{status: "hidden", content: "approved words"} = Repo.get!(Comment, comment.uuid)
      assert render(view) =~ "This comment is no longer available."
    end

    # Runs `fun` once, right after the component has read the comment (its
    # media preload is the last query of that read) and before it writes.
    defp between_read_and_write(fun) do
      test = self()
      id = "race-#{System.unique_integer([:positive])}"

      :telemetry.attach(
        id,
        Repo.config()[:telemetry_prefix] ++ [:query],
        fn _event, _measurements, meta, _config ->
          if meta.source == "phoenix_kit_comment_media" do
            :telemetry.detach(id)
            fun.()
            send(test, :raced)
          end
        end,
        nil
      )

      on_exit(fn -> :telemetry.detach(id) end)
    end

    test "an edit racing a hide does not bring the comment back", %{comment: comment} do
      {:ok, _} = PhoenixKitComments.hide_comment(comment)

      assert {:error, :status_changed} =
               PhoenixKitComments.update_comment(
                 comment,
                 %{content: "sneaky", status: "pending"},
                 require_status: "published"
               )

      assert %{status: "hidden", content: "approved words"} = Repo.get!(Comment, comment.uuid)
    end
  end
end
