defmodule PhoenixKitComments.Integration.MentionableTest do
  @moduledoc """
  A thread whose resource handler decides who can be mentioned
  (`mentionable/1`, a host's request, 2026-12-30): companies on one site must
  not learn of each other through `@`. Nobody off the list is offered,
  notified or named, a token typed by hand included.
  """

  use PhoenixKitComments.LiveCase, async: false

  import ExUnit.CaptureLog
  import PhoenixKitComments.DataCase, only: [user_fixture: 0, user_fixture: 1, comment_fixture: 2]

  alias PhoenixKit.Users.Roles
  alias PhoenixKitComments.Web.CommentsComponent

  defmodule Handler do
    @behaviour PhoenixKitComments.ResourceHandler

    @impl true
    def mentionable(thread) do
      send(Application.get_env(:phoenix_kit_comments, :mentionable_test_pid), {:asked, thread})

      case Application.get_env(:phoenix_kit_comments, :mentionable_test_answer) do
        :raise -> raise "held-secret"
        :throw -> throw(:held_secret)
        :exit -> exit(:held_secret)
        answer -> answer
      end
    end
  end

  setup do
    {:ok, _} = PhoenixKit.Settings.update_boolean_setting("mentions_enabled", true)
    PhoenixKit.Settings.update_boolean_setting_with_module("comments_enabled", true, "comments")

    handlers = Application.get_env(:phoenix_kit, :comment_resource_handlers)
    Application.put_env(:phoenix_kit, :comment_resource_handlers, %{"test_resource" => Handler})
    Application.put_env(:phoenix_kit_comments, :mentionable_test_pid, self())

    on_exit(fn ->
      if handlers,
        do: Application.put_env(:phoenix_kit, :comment_resource_handlers, handlers),
        else: Application.delete_env(:phoenix_kit, :comment_resource_handlers)

      Application.delete_env(:phoenix_kit_comments, :mentionable_test_pid)
      Application.delete_env(:phoenix_kit_comments, :mentionable_test_answer)
    end)

    writer = user_fixture()
    anna = person("Anna", "Kask")
    rival = person("Rival", "Buyer")
    answer([anna.uuid])

    %{writer: writer, anna: anna, rival: rival, r: Ecto.UUID.generate()}
  end

  defp person(first, last) do
    user = user_fixture(%{first_name: first, last_name: last})
    {:ok, _} = Roles.assign_role(user, "Admin")
    user
  end

  defp answer(answer),
    do: Application.put_env(:phoenix_kit_comments, :mentionable_test_answer, answer)

  defp no_rule, do: Application.put_env(:phoenix_kit, :comment_resource_handlers, %{})

  defp assigns(ctx, extra \\ %{}) do
    Map.merge(
      %{
        current_user: ctx.writer,
        host_pk_scope?: true,
        pk_scope: fake_scope(user: ctx.writer),
        mentions_on: true,
        resource_type: "test_resource",
        resource_uuid: ctx.r
      },
      extra
    )
  end

  defp token(user, label \\ "Typed Name"), do: "@[user:#{user.uuid}|#{label}]"

  defp pinged(user) do
    Repo.all(
      from(e in PhoenixKit.Activity.Entry,
        where: e.action == "mention.created" and e.target_uuid == ^user.uuid,
        select: e.uuid
      )
    )
    |> length()
  end

  defp write(ctx, content) do
    comment =
      comment_fixture(ctx.writer, %{
        resource_type: "test_resource",
        resource_uuid: ctx.r,
        content: content
      })

    PhoenixKitComments.sync_comment_mentions(comment, ctx.writer.uuid)
    comment
  end

  defp open(ctx, query \\ "") do
    {:ok, view, _html} =
      ctx.conn
      |> put_test_scope(fake_scope(user: ctx.writer))
      |> live("/en/test/thread/#{ctx.r}#{query}")

    view
  end

  # What the browser's hook does: the event goes to the component the field
  # names, by its cid.
  defp search(view, box, params) do
    [cid] = Regex.run(~r/data-mention-target="(\d+)"/, render(box), capture: :all_but_first)
    selector = "[data-phx-component='#{cid}']"
    view |> with_target(selector) |> render_hook("pk_mention_search", params)
  end

  # The states in which an account takes no part, listed or not.
  defp retired_accounts do
    for change <- [%{is_active: false}, %{confirmed_at: nil}, %{api_only: true}],
        do: person("Gone", "Away") |> Ecto.Changeset.change(change) |> Repo.update!()
  end

  defp thread(view), do: view |> element("#first-thread") |> render()

  describe "the suggestions" do
    test "only the listed people, for an empty query and a typed one", ctx do
      assert [%{label: "Anna Kask"}] =
               CommentsComponent.mention_suggestions(assigns(ctx), "@", "")

      assert [] = CommentsComponent.mention_suggestions(assigns(ctx), "@", "Rival")
      assert_received {:asked, %{resource_type: "test_resource", resource_uuid: r, scope: scope}}
      assert r == ctx.r
      assert scope.user.uuid == ctx.writer.uuid
    end

    test "someone with no role of their own is offered", ctx do
      clerk = user_fixture(%{first_name: "Clerk", last_name: "Oak"})
      answer([clerk.uuid, ctx.anna.uuid])
      labels = Enum.map(CommentsComponent.mention_suggestions(assigns(ctx), "@", ""), & &1.label)

      assert Enum.sort(labels) == ["Anna Kask", "Clerk Oak"]
    end

    test "the writer is not offered themselves, nor the person writing for a company", ctx do
      clerk = person("Clerk", "Oak")
      answer([ctx.writer.uuid, clerk.uuid, ctx.anna.uuid])
      company = %{ctx.writer | acting_user_uuid: clerk.uuid}

      acting = assigns(ctx, %{current_user: company, pk_scope: fake_scope(user: company)})

      assert [%{label: "Anna Kask"}] = CommentsComponent.mention_suggestions(acting, "@", "")
    end

    test "the host's own people are held to the list as well", ctx do
      people = [%{uuid: ctx.rival.uuid, title: "Rival Buyer"}]

      rows =
        CommentsComponent.mention_suggestions(assigns(ctx, %{mention_people: people}), "@", "")

      assert Enum.map(rows, & &1.label) == ["Anna Kask"]
    end

    test ":all, and a type with no rule, offer everyone", ctx do
      answer(:all)
      assert [_] = CommentsComponent.mention_suggestions(assigns(ctx), "@", "Rival")

      no_rule()
      assert [_] = CommentsComponent.mention_suggestions(assigns(ctx), "@", "Rival")
    end

    test "a rule that fails offers nobody, and its message is not logged", ctx do
      for broken <- [:raise, :throw, :exit, nil, "all", %{}] do
        answer(broken)

        log =
          capture_log(fn ->
            assert [] = CommentsComponent.mention_suggestions(assigns(ctx), "@", "")
          end)

        assert log =~ "mentionable/1 failed"
        refute log =~ "held"
      end
    end

    test "`mention_records={false}` offers no records", ctx do
      off = assigns(ctx, %{mention_records: false})
      assert [] = CommentsComponent.mention_suggestions(off, "#", "a")
      assert [%{trigger: "@"}] = CommentsComponent.leaf_mention_suggestions(false)
      assert [%{trigger: "@"}, %{trigger: "#"}] = CommentsComponent.leaf_mention_suggestions()
    end
  end

  describe "the plain textarea" do
    test "the component answers its search, with the listed people only", ctx do
      view = open(ctx, "?mentions=plain&open=1")
      box = element(view, "textarea[phx-hook='MentionInput'][data-mention-target]")
      assert has_element?(box)

      search(view, box, %{"kind" => "user", "query" => "", "seq" => 4})
      assert_reply(view, %{seq: 4, results: [%{title: "Anna Kask", token: token}]})
      assert token == token(ctx.anna, "Anna Kask")

      search(view, box, %{"kind" => "user", "query" => "Riv", "seq" => 5})
      assert_reply(view, %{seq: 5, results: []})
    end

    test "without records the hint names people only", ctx do
      view = open(ctx, "?mentions=people&open=1")
      assert thread(view) =~ "Type @ to mention someone."
      refute thread(view) =~ "to link a record"

      box = element(view, "textarea[data-mention-target]")
      search(view, box, %{"kind" => "resource", "query" => "a", "seq" => 1})
      assert_reply(view, %{seq: 1, results: []})
    end

    test "a thread with no rule leaves the search to the page, as before", ctx do
      no_rule()
      view = open(ctx, "?mentions=plain&open=1")
      assert has_element?(view, "textarea[phx-hook='MentionInput']:not([data-mention-target])")
    end
  end

  describe "the notification" do
    test "a token typed by hand notifies nobody off the list", ctx do
      write(ctx, "Hi #{token(ctx.anna)} and #{token(ctx.rival)}")
      assert pinged(ctx.anna) == 1
      assert pinged(ctx.rival) == 0
    end

    test "nor does an upper-case uuid", ctx do
      write(ctx, "Hi @[user:#{String.upcase(ctx.rival.uuid)}|x]")
      assert pinged(ctx.rival) == 0
    end

    test "someone listed with no role of their own is notified", ctx do
      clerk = user_fixture()
      answer([clerk.uuid])
      write(ctx, "Hi #{token(clerk)}")
      assert pinged(clerk) == 1
    end

    test "a listed account that is inactive, unconfirmed or API only is not", ctx do
      for user <- retired_accounts() do
        answer([user.uuid])
        write(ctx, "Hi #{token(user)}")
        assert pinged(user) == 0
      end
    end

    test "the person writing for a company does not notify themselves, with a rule or not", ctx do
      clerk = person("Clerk", "Oak")
      company = %{ctx.writer | acting_user_uuid: clerk.uuid}
      text = "Note to #{token(clerk)} and #{token(ctx.anna)}"
      attrs = %{content: text, acting_user: clerk.uuid}

      for {rule, told} <- [{fn -> answer([clerk.uuid, ctx.anna.uuid]) end, 2}, {&no_rule/0, 4}] do
        rule.()

        # With the session's scope, and later without one, as on approval.
        for scope <- [fake_scope(user: company), nil] do
          {:ok, comment} =
            PhoenixKitComments.create_comment("test_resource", ctx.r, ctx.writer.uuid, attrs)

          PhoenixKitComments.sync_comment_mentions(comment, ctx.writer.uuid, scope)
        end

        assert pinged(clerk) == 0
        assert pinged(ctx.anna) == told
      end
    end

    test "a rule that fails notifies nobody", ctx do
      answer(:raise)
      capture_log(fn -> write(ctx, "Hi #{token(ctx.anna)}") end)
      assert pinged(ctx.anna) == 0
    end

    test "a comment and an edit made in the thread follow the rule", ctx do
      view = open(ctx, "?mentions=plain&open=1")

      view
      |> element("form[phx-submit='add_comment']")
      |> render_submit(%{"comment" => "First #{token(ctx.rival)}"})

      assert pinged(ctx.rival) == 0

      [comment] = PhoenixKitComments.list_comments("test_resource", ctx.r)
      render_click(element(view, "[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']"))

      view
      |> element("form[phx-submit='save_edit']")
      |> render_submit(%{"content" => "Now #{token(ctx.anna)} and #{token(ctx.rival)}"})

      assert pinged(ctx.anna) == 1
      assert pinged(ctx.rival) == 0
    end

    test "approval asks for the author", ctx do
      PhoenixKit.Settings.update_boolean_setting("comments_moderation", true)
      on_exit(fn -> PhoenixKit.Settings.update_boolean_setting("comments_moderation", false) end)

      comment = write(ctx, "Hi #{token(ctx.anna)} and #{token(ctx.rival)}")
      assert comment.status == "pending"
      refute_received {:asked, _}

      {:ok, _} = PhoenixKitComments.approve_comment(comment)
      assert_received {:asked, %{scope: scope}}
      assert scope.user.uuid == ctx.writer.uuid
      assert pinged(ctx.anna) == 1
      assert pinged(ctx.rival) == 0
    end

    # With the role switcher on, a scope read without a session is narrowed to
    # the default role, and the mention made under the other one was lost.
    test "approval asks with every role the author holds", ctx do
      for role <- ["Seller", "Support"] do
        {:ok, _} = Roles.create_role(%{name: role})
        {:ok, _} = Roles.assign_role(ctx.writer, role)
      end

      for key <- ["comments_moderation", "role_switcher_enabled"] do
        PhoenixKit.Settings.update_boolean_setting(key, true)
        on_exit(fn -> PhoenixKit.Settings.update_boolean_setting(key, false) end)
      end

      comment = write(ctx, "Hi #{token(ctx.anna)}")
      {:ok, _} = PhoenixKitComments.approve_comment(comment)

      assert_received {:asked, %{scope: scope}}
      assert "Seller" in scope.cached_roles
      assert "Support" in scope.cached_roles
    end

    test "a type with no rule notifies as before", ctx do
      no_rule()
      write(ctx, "Hi #{token(ctx.rival)}")
      assert pinged(ctx.rival) == 1
    end
  end

  describe "what a reader sees" do
    test "someone off the list is the words typed: no name, no uuid, no link", ctx do
      write(ctx, "Hi #{token(ctx.anna)}, not #{token(ctx.rival, "who <b>is</b> this")}")
      html = thread(open(ctx))

      assert html =~ ~s(data-mention-user="#{ctx.anna.uuid}")
      assert html =~ "Anna Kask"
      assert html =~ "@who &lt;b&gt;is&lt;/b&gt; this"
      refute html =~ "Rival"
      refute html =~ ctx.rival.uuid
      refute html =~ "PKCHIP"
    end

    test "a listed person with no role is named; an inactive one is not", ctx do
      clerk = user_fixture(%{first_name: "Clerk", last_name: "Oak"})
      [gone | _] = retired_accounts()
      answer([clerk.uuid, gone.uuid])
      write(ctx, "Hi #{token(clerk)} and #{token(gone, "typed")}")
      html = thread(open(ctx))

      assert html =~ "Clerk Oak"
      assert html =~ "@typed"
      refute html =~ "Gone Away"
    end

    test "a person named through `#` is held to the rule too", ctx do
      write(ctx, "See #[user:#{ctx.rival.uuid}|x]")
      html = thread(open(ctx))
      refute html =~ "Rival"
      refute html =~ ctx.rival.uuid
    end

    test "a rule that fails names nobody", ctx do
      write(ctx, "Hi #{token(ctx.anna)}")
      answer(:raise)

      capture_log(fn ->
        html = thread(open(ctx))
        assert html =~ "@Typed Name"
        refute html =~ "Anna"
      end)
    end

    test "a type with no rule names them as before", ctx do
      no_rule()
      write(ctx, "Hi #{token(ctx.rival)}")
      assert thread(open(ctx)) =~ "Rival Buyer"
    end
  end
end
