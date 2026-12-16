defmodule PhoenixKitComments.Web.ActingPersonLiveTest do
  @moduledoc """
  A thread in a session where a person acts for an organization: what the
  component records at submit, what its activity entries carry, and what the
  header shows each reader (`acting_person`).

  The session's user is the organization's account with core's
  `acting_user_uuid` on it; the person is another user.
  """
  use PhoenixKitComments.LiveCase

  alias PhoenixKit.Users.Auth.User
  alias PhoenixKitComments.Comment

  defmodule ManagesAll do
    @moduledoc false
    @behaviour PhoenixKitComments.ResourceHandler

    @impl true
    def moderatable_resources(_type, _scope), do: :all
  end

  setup do
    PhoenixKit.Settings.update_boolean_setting_with_module("comments_enabled", true, "comments")

    organization = user_fixture(%{first_name: "Oak", last_name: "Works"})
    person = user_fixture(%{first_name: "Anna", last_name: "Tamm"})

    %{
      organization: organization,
      person: person,
      # The session core builds when Anna enters Oak Works.
      acting: acting_scope(organization, person),
      resource_uuid: Ecto.UUID.generate()
    }
  end

  # One of the company's own people: no admin role, no comments key.
  defp acting_scope(%User{} = organization, person, opts \\ []) do
    scope =
      fake_scope(
        user: %{organization | acting_user_uuid: person.uuid},
        roles: Keyword.get(opts, :roles, ["User"]),
        permissions: Keyword.get(opts, :permissions, [])
      )

    %{scope | impersonated_by_uuid: opts[:impersonated_by]}
  end

  defp path(resource_uuid, query \\ ""), do: "/en/test/thread/#{resource_uuid}#{query}"

  defp post_comment(view, text) do
    view |> element("button[phx-click='open_composer']") |> render_click()
    view |> element("form[phx-submit='add_comment']") |> render_submit(%{"comment" => text})
  end

  defp only_comment(resource_uuid) do
    assert [comment] = PhoenixKitComments.list_comments("test_resource", resource_uuid)
    comment
  end

  # A comment Anna wrote for Oak Works, made the way the component makes it.
  defp written_for_organization(ctx, attrs \\ %{}) do
    {:ok, comment} =
      PhoenixKitComments.create_comment(
        "test_resource",
        ctx.resource_uuid,
        ctx.organization.uuid,
        Map.merge(
          %{
            content: "from the company",
            attribution: %{mode: "personal", label: "Oak Works"},
            acting_user: ctx.person.uuid
          },
          attrs
        )
      )

    comment
  end

  # The header's name for a comment, as text.
  defp header_name(html, comment) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(~s(#pk-comment-#{comment.uuid} [data-comment-author]))
    |> LazyHTML.text()
    |> String.trim()
  end

  describe "writing in an acting session" do
    test "the comment records the person; the organization stays its author", ctx do
      {:ok, view, _html} = ctx.conn |> put_test_scope(ctx.acting) |> live(path(ctx.resource_uuid))
      post_comment(view, "hello from Anna")

      comment = only_comment(ctx.resource_uuid)
      assert comment.user_uuid == ctx.organization.uuid
      assert comment.author_display_name == "Oak Works"
      assert comment.acting_user_uuid == ctx.person.uuid
      assert comment.acting_display_name == "Anna Tamm"

      assert_activity_logged("comments.comment_created",
        resource_uuid: comment.uuid,
        actor_uuid: ctx.organization.uuid,
        metadata_has: %{"acting_user_uuid" => ctx.person.uuid}
      )
    end

    test "a host that passes no scope: the person is read from current_user", ctx do
      {:ok, view, _html} =
        ctx.conn |> put_test_scope(ctx.acting) |> live(path(ctx.resource_uuid, "?no_scope=1"))

      post_comment(view, "hello from Anna")

      comment = only_comment(ctx.resource_uuid)
      assert comment.acting_user_uuid == ctx.person.uuid
      assert comment.acting_display_name == "Anna Tamm"
    end

    test "a person's own session records nobody", ctx do
      scope = fake_scope(user: ctx.person, roles: ["User"], permissions: [])
      {:ok, view, _html} = ctx.conn |> put_test_scope(scope) |> live(path(ctx.resource_uuid))
      post_comment(view, "hello from me")

      comment = only_comment(ctx.resource_uuid)
      assert comment.user_uuid == ctx.person.uuid
      assert comment.acting_user_uuid == nil
      assert comment.acting_display_name == nil
    end

    test "a session someone signed in to is logged with who did", ctx do
      support = user_fixture()
      scope = acting_scope(ctx.organization, ctx.person, impersonated_by: support.uuid)

      {:ok, view, _html} = ctx.conn |> put_test_scope(scope) |> live(path(ctx.resource_uuid))
      post_comment(view, "hello")

      comment = only_comment(ctx.resource_uuid)

      assert_activity_logged("comments.comment_created",
        resource_uuid: comment.uuid,
        metadata_has: %{
          "acting_user_uuid" => ctx.person.uuid,
          "impersonated_by_uuid" => support.uuid
        }
      )
    end

    test "an edit and a delete are logged with the person who made them; the comment keeps its writer",
         ctx do
      comment = written_for_organization(ctx)

      # A colleague in the same company: the same account, another person.
      colleague = user_fixture(%{first_name: "Mart", last_name: "Saar"})
      scope = acting_scope(ctx.organization, colleague)

      {:ok, view, _html} = ctx.conn |> put_test_scope(scope) |> live(path(ctx.resource_uuid))

      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      view |> element("form[phx-submit='save_edit']") |> render_submit(%{"content" => "edited"})

      assert %Comment{
               content: "edited",
               acting_user_uuid: writer,
               acting_display_name: "Anna Tamm"
             } = Repo.get!(Comment, comment.uuid)

      assert writer == ctx.person.uuid

      assert_activity_logged("comments.comment_updated",
        resource_uuid: comment.uuid,
        actor_uuid: ctx.organization.uuid,
        metadata_has: %{"acting_user_uuid" => colleague.uuid}
      )

      view
      |> element("button[phx-click='delete_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

      assert Repo.get!(Comment, comment.uuid).status == "deleted"

      assert_activity_logged("comments.comment_deleted",
        resource_uuid: comment.uuid,
        actor_uuid: ctx.organization.uuid,
        metadata_has: %{"acting_user_uuid" => colleague.uuid}
      )
    end
  end

  describe "what the header shows (acting_person)" do
    setup ctx do
      %{comment: written_for_organization(ctx)}
    end

    defp header_for(ctx, query, scope \\ nil) do
      {:ok, _view, html} =
        ctx.conn
        |> put_test_scope(scope || ctx.acting)
        |> live(path(ctx.resource_uuid, query))

      {header_name(html, ctx.comment), html}
    end

    test "a host that never heard of it shows the organization, as before", ctx do
      {name, html} = header_for(ctx, "")

      assert name == "Oak Works"
      refute html =~ "Anna Tamm"
      refute html =~ "data-acting-person"
    end

    test ":organization is the same", ctx do
      {name, html} = header_for(ctx, "?acting=organization")

      assert name == "Oak Works"
      refute html =~ "Anna Tamm"
    end

    test ":person shows the person's name", ctx do
      {name, html} = header_for(ctx, "?acting=person")

      assert name == "Anna Tamm"
      refute html =~ "Oak Works"
      assert html =~ ~s(data-acting-person="person")
    end

    test ":both shows the organization and the person", ctx do
      {name, html} = header_for(ctx, "?acting=both")

      assert name == "Oak Works · via Anna Tamm"
      assert html =~ ~s(data-acting-person="both")
    end

    test "only viewers with users access get email-derived avatars", ctx do
      staff = fake_scope(user: user_fixture(), permissions: ["users"])

      for query <- ["", "?acting=person", "?acting=both"] do
        {_, html} = header_for(ctx, query)
        refute html =~ "gravatar.com/avatar/"

        {_, html} = header_for(ctx, query, staff)
        assert html =~ "gravatar.com/avatar/"
      end
    end

    test "a function decides per viewer: the company's people see the person, staff both", ctx do
      assert {"Anna Tamm", _html} = header_for(ctx, "?acting=by_viewer")

      staff = fake_scope(user: user_fixture())
      assert {"Oak Works · via Anna Tamm", _html} = header_for(ctx, "?acting=by_viewer", staff)
    end

    test "the function is asked with the scope the component builds when the host passes none",
         ctx do
      assert {"Anna Tamm", _html} = header_for(ctx, "?acting=by_viewer&no_scope=1")
    end

    test "a function that raises, or answers something else, shows the organization", ctx do
      assert {"Oak Works", html} = header_for(ctx, "?acting=raises")
      refute html =~ "Anna Tamm"

      assert {"Oak Works", html} = header_for(ctx, "?acting=junk")
      refute html =~ "Anna Tamm"
    end

    test "the frozen name is shown after the person is renamed or deleted", ctx do
      ctx.person |> Ecto.Changeset.change(first_name: "Hanna") |> Repo.update!()
      assert {"Anna Tamm", html} = header_for(ctx, "?acting=person")

      initials =
        html
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#pk-comment-#{ctx.comment.uuid} .avatar")
        |> LazyHTML.text()
        |> String.trim()

      assert initials == "AT"

      Repo.delete!(Repo.get!(User, ctx.person.uuid))
      assert {"Anna Tamm", _html} = header_for(ctx, "?acting=person")
      assert {"Oak Works · via Anna Tamm", _html} = header_for(ctx, "?acting=both")
    end
  end

  describe "comments with no choice" do
    test "one with no recorded person shows as it did, whatever the mode", ctx do
      {:ok, comment} =
        PhoenixKitComments.create_comment(
          "test_resource",
          ctx.resource_uuid,
          ctx.organization.uuid,
          %{content: "from before", attribution: %{mode: "personal", label: "Oak Works"}}
        )

      for query <- ["?acting=person", "?acting=both", "?acting=by_viewer"] do
        {:ok, _view, html} =
          ctx.conn |> put_test_scope(ctx.acting) |> live(path(ctx.resource_uuid, query))

        assert header_name(html, comment) == "Oak Works"
        refute html =~ "data-acting-person"
      end
    end

    test "one posted as a project keeps the project's name", ctx do
      comment =
        written_for_organization(ctx, %{
          attribution: %{
            mode: "project",
            label: "Harbour House",
            project_uuid: Ecto.UUID.generate()
          }
        })

      # The person is on the row for whoever is entitled to ask…
      assert comment.acting_user_uuid == ctx.person.uuid

      # …and never in the thread, where the project speaks.
      for query <- ["?acting=person", "?acting=both"] do
        {:ok, _view, html} =
          ctx.conn |> put_test_scope(ctx.acting) |> live(path(ctx.resource_uuid, query))

        assert header_name(html, comment) == "Harbour House"
        refute html =~ "Anna Tamm"
      end
    end
  end

  describe "the moderation page" do
    test "names the person behind the organization, in the list and in the modal", ctx do
      comment = written_for_organization(ctx)
      moderator = fake_scope(user: user_fixture())

      {:ok, view, html} = ctx.conn |> put_test_scope(moderator) |> live("/en/admin/comments")

      # `comments.moderate_all` shows the account's email; the person is a name.
      assert html =~ "#{ctx.organization.email} · via Anna Tamm"
      refute html =~ ctx.person.email

      html = render_click(view, "view_comment", %{"uuid" => comment.uuid})
      assert html =~ "#{ctx.organization.email} · via Anna Tamm"
    end

    test "a moderator without the emails key sees both names", ctx do
      # The base key alone: comments on the records a handler says the viewer
      # manages, with authors' names instead of their emails.
      previous = Application.get_env(:phoenix_kit, :comment_resource_handlers)
      Application.put_env(:phoenix_kit, :comment_resource_handlers, %{"managed" => ManagesAll})

      on_exit(fn ->
        if previous,
          do: Application.put_env(:phoenix_kit, :comment_resource_handlers, previous),
          else: Application.delete_env(:phoenix_kit, :comment_resource_handlers)
      end)

      {:ok, _comment} =
        PhoenixKitComments.create_comment("managed", ctx.resource_uuid, ctx.organization.uuid, %{
          content: "from the company",
          attribution: %{mode: "personal", label: "Oak Works"},
          acting_user: ctx.person.uuid
        })

      moderator = fake_scope(user: user_fixture(), permissions: ["comments"])
      {:ok, _view, html} = ctx.conn |> put_test_scope(moderator) |> live("/en/admin/comments")

      assert html =~ "Oak Works · via Anna Tamm"
      refute html =~ ctx.organization.email
      refute html =~ ctx.person.email
    end

    test "a comment with no recorded person reads as before", ctx do
      {:ok, _comment} =
        PhoenixKitComments.create_comment("test_resource", ctx.resource_uuid, ctx.person.uuid, %{
          content: "plain"
        })

      moderator = fake_scope(user: user_fixture())
      {:ok, _view, html} = ctx.conn |> put_test_scope(moderator) |> live("/en/admin/comments")

      assert html =~ ctx.person.email
      refute html =~ "· via"
    end
  end
end
