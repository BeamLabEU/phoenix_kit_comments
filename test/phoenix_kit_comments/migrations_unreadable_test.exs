defmodule PhoenixKitComments.MigrationsUnreadableTest do
  @moduledoc """
  A version that cannot be read raises. It never reads as 0: 0 means "not
  installed", and `mix phoenix_kit.update` answers it with a new migration.
  """
  use ExUnit.Case, async: false

  alias PhoenixKit.Migrations.ModuleChain.UnreadableError
  alias PhoenixKitComments.Migrations

  defmodule ErrorRepo do
    def query(_sql, _params, _opts \\ []),
      do: {:error, %DBConnection.ConnectionError{message: "down"}}
  end

  defmodule DeadPoolRepo do
    def query(_sql, _params, _opts \\ []), do: exit({:noproc, :dead_pool})
  end

  setup do
    repo = Application.get_env(:phoenix_kit, :repo)
    on_exit(fn -> Application.put_env(:phoenix_kit, :repo, repo) end)
  end

  for repo <- [ErrorRepo, DeadPoolRepo] do
    test "#{inspect(repo)}: raises instead of answering 0" do
      Application.put_env(:phoenix_kit, :repo, unquote(repo))
      assert_raise UnreadableError, fn -> Migrations.migrated_version_runtime() end
    end
  end
end
