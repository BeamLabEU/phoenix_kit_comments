defmodule PhoenixKitComments.Web.CSP do
  @moduledoc """
  The host's Content-Security-Policy nonce for the inline `<style>` tags this module renders,
  and for those of the Leaf editor.

      <style nonce={PhoenixKitComments.Web.CSP.nonce(:style)}>

  The nonce is core's (`PhoenixKitWeb.CSP`), which a core older than the one that introduced
  it does not have: there this answers `nil`, and `nonce={nil}` renders no attribute, as
  before. Inline event handlers cannot take a nonce at all; `phoenix_kit_comments.js`
  ("DECLARATIVE HANDLERS") does their work. `test/csp_inline_tags_test.exs` enforces both.

  ## The Leaf editor

  Leaf renders an inline stylesheet. Releases with the bundle check also render an inline
  diagnostic script. Pass their nonces as live component attributes:

      <.live_component
        module={Leaf}
        script_nonce={PhoenixKitComments.Web.CSP.nonce(:script) || ""}
        style_nonce={PhoenixKitComments.Web.CSP.nonce(:style)}
      />

  `script_nonce` is a string to Leaf, `""` for none; `style_nonce` is `nil` for none. Leaf
  before 0.13.5 has no `style_nonce`: through `<.live_component module={Leaf}>` it ignores
  it, without a warning, and puts `script_nonce` on the `<style>` too. Only through that
  form: `<.leaf_editor>` declares its attributes and warns on such a Leaf.

  ## The live session

  The nonces are in the process that renders. Core's plug covers a dead render and core's
  live sessions the connected one. The component is also embedded in a host's own pages: one
  in a `live_session` outside core's needs `session: {PhoenixKitWeb.CSP, :live_session, []}`
  and `on_mount: [PhoenixKitWeb.CSP]` (core 3.10 and later), or the nonces are `nil` once
  connected.
  """

  @core PhoenixKitWeb.CSP

  @doc """
  The nonce of the current page for `kind`, or `nil` when the host set none or core has no
  nonce support.
  """
  @spec nonce(:script | :style) :: String.t() | nil
  def nonce(kind) when kind in [:script, :style] do
    case core(:nonce, [kind], nil) do
      value when is_binary(value) and value != "" -> value
      _ -> nil
    end
  end

  # The one call into core: `apply/3`, because the core floor has no such module and a direct
  # call would not pass the compiler or dialyzer there.
  defp core(function, args, default) do
    if Code.ensure_loaded?(@core) and function_exported?(@core, function, length(args)) do
      apply(@core, function, args)
    else
      default
    end
  end
end
