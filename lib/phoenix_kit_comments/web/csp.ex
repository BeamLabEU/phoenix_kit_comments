defmodule PhoenixKitComments.Web.CSP do
  @moduledoc """
  The host's Content-Security-Policy nonce for the inline `<style>` tags this module renders,
  and for those of the Leaf editor.

      <style nonce={PhoenixKitComments.Web.CSP.nonce(:style)}>

  The nonce is core's (`PhoenixKitWeb.CSP`); with none set this answers `nil`, and
  `nonce={nil}` renders no attribute. Inline event handlers cannot take a nonce at all;
  `phoenix_kit_comments.js` ("DECLARATIVE HANDLERS") does their work.
  `test/csp_inline_tags_test.exs` enforces both.

  ## The Leaf editor

  Leaf renders an inline stylesheet. Releases with the bundle check also render an inline
  diagnostic script. Pass their nonces as live component attributes:

      <.live_component
        module={Leaf}
        script_nonce={PhoenixKitComments.Web.CSP.nonce(:script) || ""}
        style_nonce={PhoenixKitComments.Web.CSP.nonce(:style)}
      />

  `script_nonce` is a string to Leaf, `""` for none; `style_nonce` is `nil` for none.

  ## The live session

  The nonces are in the process that renders. Core's plug covers a dead render and core's
  live sessions the connected one. The component is also embedded in a host's own pages: one
  in a `live_session` outside core's needs `session: {PhoenixKitWeb.CSP, :live_session, []}`
  and `on_mount: [PhoenixKitWeb.CSP]`, or the nonces are `nil` once connected.
  """

  @doc """
  The nonce of the current page for `kind`, or `nil` when the host set none.
  """
  @spec nonce(:script | :style) :: String.t() | nil
  def nonce(kind) when kind in [:script, :style] do
    case PhoenixKitWeb.CSP.nonce(kind) do
      value when is_binary(value) and value != "" -> value
      _ -> nil
    end
  end
end
