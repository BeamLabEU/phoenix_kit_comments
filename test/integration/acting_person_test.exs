defmodule PhoenixKitComments.Integration.ActingPersonTest do
  @moduledoc """
  The person behind an organization's acting session, on the comment.

  In such a session the account is the organization's (`user_uuid`) and the
  person is somebody else. `create_comment/4` takes the person from server
  code as `:acting_user`, stores their uuid and freezes their name, and
  writes them to the activity entry. Requested by a host whose every
  company is a managed organization: 21 of its 36 comments were signed with
  a company's name and nothing said which of its people wrote them.
  """
  use PhoenixKitComments.DataCase, async: false

  alias PhoenixKit.Users.Auth.User
  alias PhoenixKitComments.Comment

  defmodule Handler do
    @moduledoc false
    @behaviour PhoenixKitComments.ResourceHandler

    @impl true
    def on_comment_created(_type, _uuid, comment) do
      send(
        :persistent_term.get({__MODULE__, :pid}),
        {:created, comment.acting_user_uuid, comment.acting_display_name}
      )
    end
  end

  @type_name "acting_probe"

  setup do
    :persistent_term.put({Handler, :pid}, self())
    previous = Application.get_env(:phoenix_kit, :comment_resource_handlers)
    Application.put_env(:phoenix_kit, :comment_resource_handlers, %{@type_name => Handler})

    on_exit(fn ->
      :persistent_term.erase({Handler, :pid})

      if previous,
        do: Application.put_env(:phoenix_kit, :comment_resource_handlers, previous),
        else: Application.delete_env(:phoenix_kit, :comment_resource_handlers)
    end)

    %{
      organization: user_fixture(%{first_name: "Oak", last_name: "Works"}),
      person: user_fixture(%{first_name: "Anna", last_name: "Tamm"}),
      resource_uuid: Ecto.UUID.generate()
    }
  end

  defp create(ctx, attrs) do
    PhoenixKitComments.create_comment(
      @type_name,
      ctx.resource_uuid,
      ctx.organization.uuid,
      Map.merge(%{content: "hello"}, attrs)
    )
  end

  describe "create_comment/4 with :acting_user" do
    test "stores the person and freezes their name; the account stays the author", ctx do
      assert {:ok, comment} = create(ctx, %{acting_user: ctx.person.uuid})

      assert comment.user_uuid == ctx.organization.uuid
      assert comment.acting_user_uuid == ctx.person.uuid
      assert comment.acting_display_name == "Anna Tamm"

      # What every reader of the row gets, not only the returned struct.
      assert %Comment{acting_user_uuid: uuid, acting_display_name: "Anna Tamm"} =
               PhoenixKitComments.get_comment(comment.uuid)

      assert uuid == ctx.person.uuid

      assert [%Comment{acting_display_name: "Anna Tamm"}] =
               PhoenixKitComments.list_comments(@type_name, ctx.resource_uuid)
    end

    test "the resource handler is handed the person", ctx do
      {:ok, _comment} = create(ctx, %{acting_user: ctx.person.uuid})

      person_uuid = ctx.person.uuid
      assert_received {:created, ^person_uuid, "Anna Tamm"}
    end

    test "the activity entry names the person, and who signed in as them", ctx do
      support = user_fixture()

      {:ok, comment} =
        create(ctx, %{acting_user: ctx.person.uuid, impersonated_by_uuid: support.uuid})

      assert_activity_logged("comments.comment_created",
        resource_uuid: comment.uuid,
        actor_uuid: ctx.organization.uuid,
        metadata_has: %{
          "acting_user_uuid" => ctx.person.uuid,
          "impersonated_by_uuid" => support.uuid
        }
      )
    end

    test "a comment in a person's own session records nobody", ctx do
      assert {:ok, comment} = create(ctx, %{})
      assert comment.acting_user_uuid == nil
      assert comment.acting_display_name == nil

      row = assert_activity_logged("comments.comment_created", resource_uuid: comment.uuid)
      refute Map.has_key?(row.metadata, "acting_user_uuid")
      refute Map.has_key?(row.metadata, "impersonated_by_uuid")
    end

    test "an account acting for itself records nobody", ctx do
      assert {:ok, comment} =
               create(ctx, %{acting_user: String.upcase(ctx.organization.uuid)})

      assert comment.acting_user_uuid == nil
      assert comment.acting_display_name == nil
    end

    test "a name the caller gives is stored as given", ctx do
      assert {:ok, comment} =
               create(ctx, %{acting_user: %{uuid: ctx.person.uuid, display_name: " A. Tamm "}})

      assert comment.acting_user_uuid == ctx.person.uuid
      assert comment.acting_display_name == "A. Tamm"
    end

    test "a map without a name reads it from the person", ctx do
      assert {:ok, comment} = create(ctx, %{acting_user: %{uuid: ctx.person.uuid}})
      assert comment.acting_display_name == "Anna Tamm"
    end

    test "a person that does not exist is refused, before and at the insert", ctx do
      missing = Ecto.UUID.generate()

      assert {:error, :invalid_acting_user} = create(ctx, %{acting_user: missing})
      assert {:error, :invalid_acting_user} = create(ctx, %{acting_user: "not-a-uuid"})
      assert {:error, :invalid_acting_user} = create(ctx, %{acting_user: %{uuid: 42}})

      # The component asks this before it stores the uploads.
      assert {:error, :invalid_acting_user} =
               PhoenixKitComments.precheck_create(
                 @type_name,
                 ctx.resource_uuid,
                 ctx.organization.uuid,
                 %{content: "hello", acting_user: missing}
               )

      assert {:error, :invalid_acting_user} =
               create(ctx, %{acting_user: %{uuid: missing, display_name: "Ghost"}})

      assert PhoenixKitComments.list_comments(@type_name, ctx.resource_uuid) == []
      refute_received {:created, _, _}
    end

    test "a supplied name cannot bypass the acting user check before consuming uploads", ctx do
      PhoenixKit.Settings.update_boolean_setting_with_module(
        "comments_attachments_enabled",
        true,
        "comments"
      )

      check = fn uuid, name ->
        PhoenixKitComments.precheck_create(
          @type_name,
          ctx.resource_uuid,
          ctx.organization.uuid,
          %{acting_user: %{uuid: uuid, display_name: name}},
          1
        )
      end

      assert :ok = check.(ctx.person.uuid, "A. Tamm")
      assert {:error, :invalid_acting_user} = check.(Ecto.UUID.generate(), "Ghost")
      assert {:error, :invalid_content} = check.(ctx.person.uuid, "An\0na")
    end

    test "the foreign key still handles a person disappearing before insert", ctx do
      changeset =
        %Comment{}
        |> Comment.changeset(%{
          resource_type: @type_name,
          resource_uuid: ctx.resource_uuid,
          user_uuid: ctx.organization.uuid,
          content: "hello"
        })
        |> Comment.put_acting_user(%{uuid: ctx.person.uuid, display_name: "Anna"})

      Repo.delete!(ctx.person)
      assert {:error, changeset} = Repo.insert(changeset)
      assert {_, opts} = changeset.errors[:acting_user_uuid]
      assert opts[:constraint] == :foreign
    end

    test "a NUL in a given name is an error, not a raise", ctx do
      assert {:error, %Ecto.Changeset{} = changeset} =
               create(ctx, %{acting_user: %{uuid: ctx.person.uuid, display_name: "An\0na"}})

      assert {_message, opts} = changeset.errors[:acting_display_name]
      assert opts[:validation] == :null_byte
    end

    test "params can never set it", ctx do
      # The shape of a form's params, forwarded as they came.
      assert {:ok, comment} =
               PhoenixKitComments.create_comment(
                 @type_name,
                 ctx.resource_uuid,
                 ctx.organization.uuid,
                 %{
                   "content" => "hello",
                   "acting_user" => ctx.person.uuid,
                   "acting_user_uuid" => ctx.person.uuid,
                   "acting_display_name" => "Somebody Else",
                   "impersonated_by_uuid" => ctx.person.uuid
                 }
               )

      assert comment.acting_user_uuid == nil
      assert comment.acting_display_name == nil

      # Nor the columns' own names from atom keys: they are not cast.
      assert {:ok, comment} =
               create(ctx, %{
                 acting_user_uuid: ctx.person.uuid,
                 acting_display_name: "Somebody Else"
               })

      assert comment.acting_user_uuid == nil
      assert comment.acting_display_name == nil
    end
  end

  describe "after the comment is written" do
    setup ctx do
      {:ok, comment} = create(ctx, %{acting_user: ctx.person.uuid})
      %{comment: comment}
    end

    test "renaming the person does not re-sign it", ctx do
      ctx.person |> Ecto.Changeset.change(first_name: "Hanna") |> Repo.update!()

      assert %Comment{acting_display_name: "Anna Tamm"} =
               PhoenixKitComments.get_comment(ctx.comment.uuid)
    end

    test "an edit cannot move it to another person", ctx do
      other = user_fixture()

      assert {:ok, updated} =
               PhoenixKitComments.update_comment(ctx.comment, %{
                 content: "edited",
                 acting_user: other.uuid,
                 acting_user_uuid: other.uuid,
                 acting_display_name: "Somebody Else"
               })

      assert updated.content == "edited"
      assert updated.acting_user_uuid == ctx.person.uuid
      assert updated.acting_display_name == "Anna Tamm"
    end

    test "deleting the person leaves the comment and the name it was written under", ctx do
      Repo.delete!(Repo.get!(User, ctx.person.uuid))

      assert %Comment{
               acting_user_uuid: nil,
               acting_display_name: "Anna Tamm",
               status: "published"
             } = PhoenixKitComments.get_comment(ctx.comment.uuid)
    end

    test "the thread loads the person, for their face", ctx do
      person_uuid = ctx.person.uuid

      assert [%Comment{acting_user: %User{uuid: ^person_uuid}}] =
               PhoenixKitComments.get_comment_tree(@type_name, ctx.resource_uuid)
    end
  end

  describe "Comment.acting_person_name/1" do
    test "is the frozen name, or nil when nobody was recorded" do
      assert Comment.acting_person_name(%Comment{acting_display_name: "Anna Tamm"}) == "Anna Tamm"
      assert Comment.acting_person_name(%Comment{acting_display_name: nil}) == nil
      assert Comment.acting_person_name(%Comment{acting_display_name: ""}) == nil
    end
  end
end
