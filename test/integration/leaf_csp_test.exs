defmodule PhoenixKitComments.Web.LeafCSPTest do
  @moduledoc """
  The thread's rich editor on a host with a nonce Content-Security-Policy: the
  inline `<style>` and `<script>` Leaf renders carry the page's nonces, in a
  composer opened after the socket connected, in an edit form, and in the first
  (dead) render of a page whose composer starts open. Two different nonces, so
  each is seen to reach its own tag.

  Not async: `csp_nonce_assign_key` is the application environment.
  """
  use PhoenixKitComments.LiveCase

  # `PhoenixKitWeb.CSP` is newer than the module's core floor, and Leaf's
  # `style_nonce` newer than what that floor admits: each is skipped, visibly,
  # where it is missing.
  @compile {:no_warn_undefined, PhoenixKitWeb.CSP}
  @core_csp? Code.ensure_loaded?(PhoenixKitWeb.CSP)
  @leaf_style_nonce? :style_nonce in Enum.map(
                       Leaf.__components__().leaf_editor.attrs,
                       & &1.name
                     )
  @missing Enum.filter(
             [
               !@core_csp? && "the installed core has no PhoenixKitWeb.CSP",
               !@leaf_style_nonce? && "the installed Leaf has no style_nonce"
             ],
             & &1
           )

  setup do
    PhoenixKit.Settings.update_boolean_setting_with_module("comments_enabled", true, "comments")
    PhoenixKit.Settings.update_boolean_setting_with_module("comments_rich_text", true, "comments")

    previous = Application.fetch_env(:phoenix_kit, :csp_nonce_assign_key)

    Application.put_env(:phoenix_kit, :csp_nonce_assign_key, %{
      script: :script_nonce,
      style: :style_nonce
    })

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:phoenix_kit, :csp_nonce_assign_key, value)
        :error -> Application.delete_env(:phoenix_kit, :csp_nonce_assign_key)
      end
    end)

    user = user_fixture()
    %{user: user, scope: fake_scope(user: user), resource_uuid: Ecto.UUID.generate()}
  end

  # What the host's own plug does.
  defp assign_nonces(conn) do
    conn
    |> assign(:script_nonce, "script-n0nce")
    |> assign(:style_nonce, "style-n0nce")
  end

  defp leaf(html, editor_id) do
    html |> LazyHTML.from_document() |> LazyHTML.query("[id='#{editor_id}'][phx-hook='Leaf']")
  end

  # The nonces of Leaf's own inline tags, one tag of each.
  defp leaf_nonces(html, editor_id) do
    for tag <- ["style", "script"], into: %{} do
      tags = html |> leaf(editor_id) |> LazyHTML.query(tag)
      assert Enum.count(tags) == 1
      {tag, LazyHTML.attribute(tags, "nonce")}
    end
  end

  defp open_composer(view) do
    html = view |> element("button[phx-click='open_composer']") |> render_click()
    [_, editor_id] = Regex.run(~r{id="(pk-comments:test-thread:draft:[^"]+)"}, html)
    {html, editor_id}
  end

  defp open_edit(view, comment) do
    html =
      view
      |> element("button[phx-click='edit_comment'][phx-value-id='#{comment.uuid}']")
      |> render_click()

    {html, "pk-comments:test-thread:edit:#{comment.uuid}"}
  end

  describe "with the host's nonces" do
    if @missing != [] do
      @describetag skip: Enum.join(@missing, "; ")
    end

    @nonces %{"style" => ["style-n0nce"], "script" => ["script-n0nce"]}

    # The host's plug assigns the nonces; its live session hands them over.
    defp live_with_nonces(conn, scope, path) do
      {:ok, view, _html} = conn |> put_test_scope(scope) |> assign_nonces() |> live(path)
      view
    end

    test "a composer opened after connect carries them", %{
      conn: conn,
      scope: scope,
      resource_uuid: r
    } do
      view = live_with_nonces(conn, scope, "/en/test/thread/#{r}")
      {html, editor_id} = open_composer(view)

      assert leaf_nonces(html, editor_id) == @nonces
      # Leaf's `style="…"` attributes, which such a policy blocks, moved aside.
      assert html |> leaf(editor_id) |> LazyHTML.attribute("data-leaf-style") != []
      assert html |> leaf(editor_id) |> LazyHTML.attribute("style") == []
    end

    test "an edit form's editor carries them", %{
      conn: conn,
      user: user,
      scope: scope,
      resource_uuid: r
    } do
      comment = PhoenixKitComments.DataCase.comment_fixture(user, %{resource_uuid: r})
      view = live_with_nonces(conn, scope, "/en/test/thread/#{r}")
      {html, editor_id} = open_edit(view, comment)

      assert leaf_nonces(html, editor_id) == @nonces
    end

    test "the first render of a thread that starts open carries them", %{
      conn: conn,
      scope: scope,
      resource_uuid: r
    } do
      # The host's plug, then core's: the request process renders the page.
      html =
        conn
        |> put_test_scope(scope)
        |> assign_nonces()
        |> PhoenixKitWeb.CSP.put_nonces()
        |> get("/en/test/thread/#{r}?open=1")
        |> html_response(200)

      assert leaf_nonces(html, "pk-comments:test-thread:draft:top") == @nonces
    end
  end

  test "without a nonce the editor renders as before", %{
    conn: conn,
    scope: scope,
    resource_uuid: r
  } do
    Application.delete_env(:phoenix_kit, :csp_nonce_assign_key)

    {:ok, view, _html} = live(put_test_scope(conn, scope), "/en/test/thread/#{r}")
    {html, editor_id} = open_composer(view)

    assert leaf_nonces(html, editor_id) == %{"style" => [""], "script" => [""]}
    assert html |> leaf(editor_id) |> LazyHTML.attribute("data-leaf-style") == []
    assert html |> leaf(editor_id) |> LazyHTML.attribute("style") != []
  end
end
