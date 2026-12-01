defmodule PhoenixKitComments.CSPInlineTagsTest do
  @moduledoc """
  The component and the admin pages of this module work under a host Content-Security-Policy
  that allows inline code by nonce only (`script-src 'self' 'nonce-…'`): every inline
  `<style>` / `<script>` carries the nonce (`PhoenixKitComments.Web.CSP.nonce/1`), the Leaf
  editor, which renders its own, is given both nonces, and there is no inline event handler
  (no nonce can cover an attribute; `data-pkc-*` attributes and the listeners in
  `phoenix_kit_comments.js` do that work).

  Source checks only; what a rendered editor carries is
  `PhoenixKitComments.Web.LeafCSPTest`.

  Modelled on core's `test/phoenix_kit_web/csp_inline_tags_test.exs`.
  """
  use ExUnit.Case, async: true

  @doc_heredoc ~r/@(?:moduledoc|doc|typedoc|shortdoc)\s+(?:~[sS])?"""\n.*?\n\s*"""/s

  @bundle "priv/static/assets/phoenix_kit_comments.js"

  # No exemptions: nothing this module renders is cached or the same for everyone.
  @tag_opening ~r/<(script|style)\b[^>]*>/s

  test "no inline <script> or <style> in lib/ is written without a nonce" do
    offenders =
      for path <- Path.wildcard("lib/**/*.{ex,heex}"),
          {opening, number} <- tag_openings(path),
          not String.contains?(opening, "src="),
          not (opening =~ "CSP.nonce("),
          do: "#{path}:#{number}"

    assert offenders == [],
           "inline tags without a nonce (feature-detect `PhoenixKitWeb.CSP.nonce/1`, " <>
             "see AGENTS.md):\n" <> Enum.join(offenders, "\n")
  end

  test "the scan sees the tags there are, with their nonce" do
    for path <- [
          "lib/phoenix_kit_comments/web/comments_component.html.heex",
          "lib/phoenix_kit_comments/web/markdown.ex"
        ] do
      assert [{opening, _line}] = tag_openings(path)
      assert opening =~ "<style nonce={PhoenixKitComments.Web.CSP.nonce(:style)}>"
    end
  end

  # The opening tag of a component that may render Leaf, up to its own `>`: a value in `{…}`
  # (braces nested) or in quotes may hold a `>`, and a render with an inner block must not
  # borrow the attributes of what is inside it.
  @component_tag ~r/<(?:\.live_component|(?:Leaf)?\.leaf_editor)(?![\w.])(?:(\{(?:[^{}]++|(?1))*+\})|"[^"]*+"|[^>{}"])*+>/

  # What names a Leaf render, however its tag reads.
  @leaf_mention ~r/\smodule=\{Leaf\}|<(?:Leaf)?\.leaf_editor(?![\w?])/

  # Leaf renders an inline `<style>` and `<script>` of its own, which the check above cannot
  # see (they are in the dependency): each render of it hands over both nonces.
  test "every Leaf editor rendered in lib/ is given both nonces" do
    sources =
      for path <- Path.wildcard("lib/**/*.{ex,heex}"),
          do: {path, path |> File.read!() |> markup_source()}

    renders = for {path, source} <- sources, tag <- leaf_renders(source), do: {path, tag}

    assert renders != [], "no Leaf render found: the pattern no longer matches the sources"

    # A tag the pattern cannot read (a brace inside a string) would be skipped silently.
    mentions =
      Enum.sum(for {_, source} <- sources, do: length(Regex.scan(@leaf_mention, source)))

    assert length(renders) == mentions

    offenders = for {path, tag} <- renders, not both_nonces?(tag), do: path

    assert offenders == [],
           "Leaf without `script_nonce` and `style_nonce`: " <> inspect(offenders)
  end

  test "the Leaf pattern matches what it is meant to" do
    assert [_] = leaf_renders(~s(<.live_component\n  id="a"\n  module={Leaf}\n/>))
    assert [_] = leaf_renders(~s(<.leaf_editor id="a" />))
    assert [_] = leaf_renders(~s(<Leaf.leaf_editor id="a" />))
    assert [] = leaf_renders(~s(<.live_component module={Other} id="a" />))
    assert [] = leaf_renders(~s(<.live_component module={Other} />\n<p module={Leaf} />))

    # A `>` inside a value does not end the tag.
    assert [tag] =
             leaf_renders(~s|<.live_component a={fn x -> %{y: x} end} b=">" module={Leaf} />|)

    assert String.ends_with?(tag, "module={Leaf} />")
  end

  # A render with an inner block ends at its own `>`, whatever the elements inside carry.
  test "only the render's own attributes count" do
    nonces =
      "script_nonce={PhoenixKitComments.Web.CSP.nonce(:script)} " <>
        "style_nonce={PhoenixKitComments.Web.CSP.nonce(:style)}"

    block = "<.live_component module={Leaf}>\n  <x #{nonces} />\n</.live_component>"

    assert [tag] = leaf_renders(block)
    refute both_nonces?(tag)
    assert [tag] = leaf_renders("<.live_component module={Leaf} #{nonces}>x</.live_component>")
    assert both_nonces?(tag)
    refute both_nonces?(String.replace(tag, "script_nonce={", "script_nonce={nil} other={"))
  end

  # Only the helper names core's module: it is newer than the core floor, and a direct call
  # anywhere else would not compile against the floor.
  test "PhoenixKitWeb.CSP is called through the feature-detecting helper only" do
    offenders =
      for path <- Path.wildcard("lib/**/*.{ex,heex}"),
          path != "lib/phoenix_kit_comments/web/csp.ex",
          {line, number} <- path |> File.read!() |> code_lines(),
          not (line =~ ~r/^\s*#/),
          line =~ ~r/PhoenixKitWeb\.CSP\.[a-z_]+\(/ or
            line =~ ~r/on_mount\(?\s*PhoenixKitWeb\.CSP\b/,
          do: "#{path}:#{number}"

    assert offenders == [], Enum.join(offenders, "\n")
  end

  defp leaf_renders(source) do
    for [tag | _] <- Regex.scan(@component_tag, source),
        tag =~ "leaf_editor" or tag =~ ~r/\smodule=\{Leaf\}/,
        do: tag
  end

  defp both_nonces?(tag) do
    tag =~ ~r/\sscript_nonce=\{[^}\n]*CSP\.nonce\(:script\)/ and
      tag =~ ~r/\sstyle_nonce=\{[^}\n]*CSP\.nonce\(:style\)/
  end

  # `nonce={…}` is HEEx. In a plain string it is rendered as written, a literal attribute
  # the browser cannot match.
  test "a `nonce={…}` attribute in an .ex file sits inside a ~H template" do
    offenders =
      for path <- Path.wildcard("lib/**/*.ex"),
          lines = path |> File.read!() |> code_lines(),
          {line, number} <- lines,
          line =~ "nonce={PhoenixKitComments.Web.CSP",
          not in_heex?(lines, number),
          do: "#{path}:#{number}"

    assert offenders == [], Enum.join(offenders, "\n")
  end

  # The nearest heredoc opener above the line is a `~H`.
  defp in_heex?(lines, number) do
    lines
    |> Enum.take(number - 1)
    |> Enum.reverse()
    |> Enum.find(fn {line, _} -> line =~ ~s(""") end)
    |> case do
      {opener, _} -> opener =~ ~s(~H""")
      nil -> false
    end
  end

  # `onclick="…"`, `onclick='…'`, `onclick={…}`, and the same with spaces around `=` for the
  # events a browser knows (a bare `on\w+ =` would also match Elixir like `only = "x"`).
  @events ~w(click dblclick change input submit reset invalid select focus blur focusin focusout
             keydown keyup keypress load error scroll wheel resize toggle contextmenu copy cut
             paste drop) ++
            ~w(mousedown mouseup mouseover mouseout mousemove mouseenter mouseleave) ++
            ~w(touchstart touchend touchmove pointerdown pointerup pointermove) ++
            ~w(dragstart dragend dragover dragenter dragleave animationend transitionend)
  @handler Regex.compile!("\\son[a-z]+=[\"'{]|\\son(?:#{Enum.join(@events, "|")})\\s*=\\s*[\"'{]")
  @js_url ~r/\b(?:href|src|action|formaction)\s*=\s*["'{]\s*["']?\s*javascript:/i

  test "no markup in lib/ carries an inline event handler" do
    offenders =
      for path <- Path.wildcard("lib/**/*.{ex,heex}"),
          {line, number} <- path |> File.read!() |> code_lines(),
          not (line =~ ~r/^\s*(#|iex>|\.\.\.>)/),
          line =~ @handler or line =~ @js_url,
          do: "#{path}:#{number}"

    assert offenders == [],
           "inline handlers (no nonce covers them; use a `phx-` binding, a hook, or a " <>
             "`data-pkc-*` attribute handled in phoenix_kit_comments.js):\n" <>
             Enum.join(offenders, "\n")
  end

  test "the handler pattern matches what it is meant to" do
    assert ~s[<ul onclick="x()">] =~ @handler
    assert ~s(<div onclick={@x}>) =~ @handler
    assert ~s(<img onerror = 'x'>) =~ @handler
    assert ~s[<a href="javascript:void(0)">] =~ @js_url
    refute ~s(<button data-pkc-blur phx-click="go">) =~ @handler
    refute ~s(only = "x") =~ @handler
  end

  test "the bundle builds no markup with an inline event handler" do
    offenders =
      for {line, number} <- bundle_lines(),
          line =~ ~r/\son[a-z]+=\\?["']/ or line =~ ~r/javascript:/i,
          do: "#{@bundle}:#{number}"

    assert offenders == [], Enum.join(offenders, "\n")
  end

  # A `<style>` / `<script>` the bundle creates is checked against the page's policy like any
  # other: it is stamped with the page's nonce (core's `PhoenixKitInternals.adoptStyle`, when
  # there) before it is inserted, and never written as a string for `innerHTML`. There is none
  # today. No `eval` either: `script-src` without 'unsafe-eval' blocks it.
  test "the bundle creates no unstamped <style>/<script>, and evaluates no strings" do
    lines = bundle_lines()

    offenders =
      for {{line, number}, index} <- Enum.with_index(lines),
          next = lines |> Enum.slice(index + 1, 4) |> Enum.map(&elem(&1, 0)),
          problem = bundle_problem(line, next),
          do: "#{@bundle}:#{number} #{problem}"

    assert offenders == [], Enum.join(offenders, "\n")
  end

  defp bundle_problem(line, next_lines) do
    cond do
      line =~ ~r/createElement\(["'](?:style|script)["']\)/ and
          not Enum.any?(next_lines, &(&1 =~ "adoptStyle")) ->
        "creates a <style>/<script> that is not stamped in the next lines"

      line =~ ~r/["'`]<(?:style|script)\b/ ->
        "builds a <style>/<script> tag as a string"

      line =~ ~r/\beval\(|new Function\(/ ->
        "evaluates a string"

      true ->
        nil
    end
  end

  # The bundle's lines without its comment lines.
  defp bundle_lines do
    @bundle
    |> File.read!()
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.reject(fn {line, _} -> line =~ ~r{^\s*(//|\*)} end)
  end

  # The attributes that replaced the inline handlers are only as good as the listener behind
  # them: each one the markup uses is handled in the bundle, and the other way round.
  test "every data-pkc-* attribute in the markup has its listener in the bundle" do
    used =
      for path <- Path.wildcard("lib/**/*.{ex,heex}"),
          [name] <- Regex.scan(~r/data-pkc-[a-z-]+/, File.read!(path)),
          uniq: true,
          do: name

    handled =
      for {line, _} <- bundle_lines(),
          [name] <- Regex.scan(~r/data-pkc-[a-z-]+/, line),
          uniq: true,
          do: name

    assert Enum.sort(used) == ["data-pkc-blur", "data-pkc-img-error", "data-pkc-no-enter"]
    assert Enum.sort(handled) == Enum.sort(used)
  end

  test "the bundle is the only JavaScript the module ships" do
    assert Path.wildcard("{lib,priv}/**/*.{js,ts}") == [@bundle]
  end

  # Every opening `<script …>` / `<style …>` of the file with the line it starts on.
  defp tag_openings(path) do
    source = path |> File.read!() |> markup_source()

    for [{start, length}] <- Regex.scan(@tag_opening, source, return: :index, capture: :first) do
      line = source |> binary_part(0, start) |> String.split("\n") |> length()
      {binary_part(source, start, length), line}
    end
  end

  # The source with what is not markup blanked, line numbers kept: documentation, HEEx
  # comments and Elixir comment lines (a tag there is prose).
  defp markup_source(source) do
    blank = fn text -> String.replace(text, ~r/[^\n]/, "") end

    source
    |> then(&Regex.replace(@doc_heredoc, &1, blank))
    |> then(&Regex.replace(~r/<%!--.*?--%>/s, &1, blank))
    |> then(&Regex.replace(~r/^[ \t]*#[^\n]*$/m, &1, ""))
  end

  defp code_lines(source) do
    @doc_heredoc
    |> Regex.replace(source, fn doc -> String.replace(doc, ~r/[^\n]/, "") end)
    |> String.split("\n")
    |> Enum.with_index(1)
  end
end
