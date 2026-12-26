defmodule PhoenixKitComments.Integration.ConcurrentDetachTest do
  @moduledoc """
  Two attachments of a text-less comment removed at the same moment.

  Each removal checks that the comment keeps something to show, then
  detaches. Unlocked, both counted two attachments, both went ahead, and the
  comment was left blank on the page. The check runs under the comment row's
  lock now, so the second removal sees what the first one left.
  """
  use ExUnit.Case, async: false

  import Ecto.Query
  import PhoenixKitComments.DataCase, only: [user_fixture: 0]

  alias Ecto.Adapters.SQL.Sandbox
  alias PhoenixKit.Modules.Storage
  alias PhoenixKit.Users.Auth.User
  alias PhoenixKitComments.{Comment, CommentMedia}
  alias PhoenixKitComments.Test.Repo

  @moduletag :integration

  defp file!(user) do
    checksum = :crypto.strong_rand_bytes(16) |> Base.encode16(case: :lower)

    %Storage.File{}
    |> Ecto.Changeset.change(%{
      original_file_name: "detach-#{checksum}.png",
      file_name: "detach-#{checksum}.png",
      mime_type: "image/png",
      file_type: "image",
      ext: "png",
      file_checksum: checksum,
      user_file_checksum: checksum,
      size: 1024,
      status: "active",
      user_uuid: user.uuid
    })
    |> Repo.insert!()
  end

  test "a second removal racing the first refuses to leave a blank comment" do
    # Real commits and independent connections: a shared sandbox transaction
    # would serialize both removals on one connection and hide the race.
    {user, comment, [first, second]} =
      Sandbox.unboxed_run(Repo, fn ->
        user = user_fixture()

        comment =
          Repo.insert!(%Comment{
            resource_type: "concurrent_detach",
            resource_uuid: Ecto.UUID.generate(),
            user_uuid: user.uuid,
            content: "",
            status: "published"
          })

        files =
          for position <- 1..2 do
            file = file!(user)

            Repo.insert!(%CommentMedia{
              comment_uuid: comment.uuid,
              file_uuid: file.uuid,
              position: position
            })

            file
          end

        {user, comment, files}
      end)

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Repo.delete_all(from(m in CommentMedia, where: m.comment_uuid == ^comment.uuid))
        Repo.delete_all(from(c in Comment, where: c.uuid == ^comment.uuid))
        Repo.delete_all(from(f in Storage.File, where: f.uuid in ^[first.uuid, second.uuid]))
        Repo.delete_all(from(u in User, where: u.uuid == ^user.uuid))
      end)
    end)

    test_pid = self()

    # The first removal, caught half-way: it holds the comment's lock and has
    # taken its file out, but not committed yet.
    holder =
      Task.async(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          Repo.transaction(fn ->
            Repo.one!(from(c in Comment, where: c.uuid == ^comment.uuid, lock: "FOR UPDATE"))

            Repo.delete_all(
              from(m in CommentMedia,
                where: m.comment_uuid == ^comment.uuid and m.file_uuid == ^first.uuid
              )
            )

            send(test_pid, :first_in_flight)

            receive do
              :commit -> :ok
            end
          end)
        end)
      end)

    assert_receive :first_in_flight, 5_000

    second_removal =
      Task.async(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          PhoenixKitComments.detach_comment_media(comment, second.uuid, log: false)
        end)
      end)

    # Unlocked, the second removal does not wait: it counts two attachments
    # and detaches. Locked, it waits for the first to finish.
    early = Task.yield(second_removal, 300)
    send(holder.pid, :commit)
    Task.await(holder)

    result =
      case early do
        {:ok, result} -> result
        nil -> Task.await(second_removal)
      end

    assert result == {:error, :only_content}

    remaining =
      Sandbox.unboxed_run(Repo, fn ->
        Repo.aggregate(from(m in CommentMedia, where: m.comment_uuid == ^comment.uuid), :count)
      end)

    assert remaining == 1
  end
end
