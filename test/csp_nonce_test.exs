defmodule PhoenixKitComments.CSPNonceTest do
  @moduledoc """
  `PhoenixKitComments.Web.CSP.nonce/1`: the page's nonce, as core's `PhoenixKitWeb.CSP` holds
  it, reaches the module's `<style>` tags, and none set renders no attribute.
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias PhoenixKitComments.Web.CSP
  alias PhoenixKitComments.Web.Markdown

  test "no nonce was set: nil, and the style tag has no nonce attribute" do
    assert CSP.nonce(:style) == nil
    assert CSP.nonce(:script) == nil

    html = render_component(&Markdown.comment_markdown_styles/1, %{})
    assert html =~ "<style>"
    refute html =~ "nonce"
  end

  test "the page's nonce, as core restores it for a LiveView, is on the style tag" do
    session = %{"phoenix_kit_csp_nonces" => %{"style" => "st-1", "script" => "sc-1"}}

    {:cont, _socket} =
      PhoenixKitWeb.CSP.on_mount(:default, %{}, session, %Phoenix.LiveView.Socket{})

    assert CSP.nonce(:style) == "st-1"
    assert CSP.nonce(:script) == "sc-1"

    html = render_component(&Markdown.comment_markdown_styles/1, %{})
    assert html =~ ~s(<style nonce="st-1">)
  end
end
