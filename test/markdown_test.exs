defmodule PhoenixKitComments.Web.MarkdownTest do
  @moduledoc """
  Comment bodies are rendered with `unsafe: true` so that markdown-adjacent
  HTML works, which makes whatever runs afterwards the security boundary.

  It used to be a handful of regexes over the rendered string. A blocklist
  over HTML loses, and this one lost in two ways that a reader of the code
  would not spot: the `<script>` pattern required a CLOSING tag, and the
  `javascript:` patterns required the attribute value to be QUOTED. Both
  payloads below executed for every reader of a thread, and again in the
  admin moderation list, which renders the same component.

  These run against the real renderer, not a stub.
  """
  use ExUnit.Case, async: true

  alias PhoenixKitComments.Web.Markdown

  @exploits [
    {"unclosed script tag", "<script>alert(document.domain)"},
    {"unquoted javascript: href", "<a href=javascript:alert(document.domain)>click me</a>"},
    {"entity-encoded javascript:", "<a href=\"javas&#99;ript:alert(1)\">x</a>"},
    {"img onerror", "<img src=x onerror=alert(1)>"},
    {"closed script tag", "<script>alert(1)</script>"},
    {"svg-wrapped script", "<svg><script>alert(1)</script></svg>"},
    {"iframe", "<iframe src=https://evil.example></iframe>"},
    {"onload on body", "<body onload=alert(1)>"},
    {"style expression", "<div style=\"background:url(javascript:alert(1))\">x</div>"},
    {"nested obfuscation", "<scr<script>ipt>alert(1)</scr</script>ipt>"}
  ]

  describe "render_markdown/1 strips executable content" do
    for {name, payload} <- @exploits do
      test "neutralises: #{name}" do
        html = Markdown.render_markdown(unquote(payload))

        refute html =~ "<script", "a script tag survived"
        refute html =~ "javascript:", "a javascript: URL survived"
        refute html =~ "onerror", "an inline event handler survived"
        refute html =~ "onload", "an inline event handler survived"
        refute html =~ "<iframe", "an iframe survived"
      end
    end
  end

  # MDEx's allow-list keeps `style` and `class` on these four. Inline CSS
  # positions an element over the page directly; a class does it through the
  # host's own stylesheet (`fixed inset-0`, daisyUI's `toast`/`alert`/`btn`).
  # Either draws a fake banner over every reader's page and over the
  # moderation page, which renders the same component.
  describe "render_markdown/1 lets no comment restyle the page" do
    for tag <- ~w(div span code pre) do
      test "#{tag}: no style" do
        html =
          Markdown.render_markdown(
            ~s(<#{unquote(tag)} style="position:fixed;inset:0;z-index:9999">x</#{unquote(tag)}>)
          )

        assert html =~ "x"
        refute html =~ "style="
        refute html =~ "position:fixed"
      end

      test "#{tag}: no class" do
        html =
          Markdown.render_markdown(
            ~s(<#{unquote(tag)} class="toast toast-top fixed inset-0 z-50">x</#{unquote(tag)}>)
          )

        assert html =~ "x"
        refute html =~ "class="
        refute html =~ "toast"
      end
    end

    test "a fenced code block still renders as code" do
      html = Markdown.render_markdown("```elixir\ndef a, do: 1\n```")

      assert html =~ "<pre>"
      assert html =~ "<code>"
      assert html =~ "def a, do: 1"
    end
  end

  describe "render_markdown/1 keeps what comments are for" do
    test "ordinary markdown still renders" do
      html = Markdown.render_markdown("**bold** _em_ `code`\n\n- a\n- b")

      assert html =~ "<strong>bold</strong>"
      assert html =~ "<em>em</em>"
      assert html =~ "<code>code</code>"
      assert html =~ "<li>a</li>"
    end

    test "links survive and carry rel" do
      html = Markdown.render_markdown("[link](https://example.com)")

      assert html =~ ~s(href="https://example.com")
      # The allow-list adds this for free; the regex pass never did.
      assert html =~ "noopener"
    end

    # The composer's `:advanced` toolbar writes these; plain MDEx drew them
    # as the literal tildes and pipes the writer never saw.
    test "what the composer's toolbar writes is drawn as the composer showed it" do
      assert Markdown.render_markdown("~~gone~~") =~ "<del>gone</del>"

      table = Markdown.render_markdown("| a | b |\n|---|---|\n| 1 | 2 |")
      assert table =~ "<table>"
      assert table =~ "<td>2</td>"
      refute table =~ "|"
    end

    test "a single tilde stays a tilde" do
      html = Markdown.render_markdown("about ~5 minutes, ~maybe~")

      assert html =~ "about ~5 minutes, ~maybe~"
      refute html =~ "<del>"
    end

    test "an empty line the writer left is kept" do
      assert Markdown.render_markdown("A\n\n\nB") =~ ~r{<p>A</p>\s*<p><br></p>\s*<p>B</p>}
      refute Markdown.render_markdown("A\n\nB") =~ "<br>"
    end

    test "the extensions open no way around the sanitiser" do
      html =
        Markdown.render_markdown(
          "| a |\n|---|\n| <img src=x onerror=alert(1)> ~~<script>x</script>~~ |"
        )

      refute html =~ "onerror"
      refute html =~ "<script"
    end

    test "blank and non-binary input are empty, not a crash" do
      assert Markdown.render_markdown(nil) == ""
      assert Markdown.render_markdown("") == ""
      assert Markdown.render_markdown(%{}) == ""
      assert Markdown.render_markdown(123) == ""
    end

    test "there is no way to ask for unsanitised output" do
      # `render_markdown/2` used to take a `sanitize` flag, and
      # `comment_markdown/1` exposed it as an attr defaulting to true. A
      # single `sanitize={false}` anywhere would have been stored XSS on
      # every reader of a thread, so the escape hatch is gone rather than
      # merely defaulted safely.
      refute function_exported?(Markdown, :render_markdown, 2)
    end
  end

  describe "inline images" do
    # A remote image is fetched by every reader's browser, and every
    # moderator's: a tracking pixel in a comment reported their IP addresses.

    test "a remote image becomes a link to it, named by its alt text" do
      html = Markdown.render_markdown("![chart](https://evil.example/pixel.png?u=1&v=2)")

      refute html =~ "<img"
      assert html =~ ~s(<a href="https://evil.example/pixel.png?u=1&amp;v=2")
      assert html =~ ">chart</a>"
    end

    test "with no alt text the link shows the address" do
      html = Markdown.render_markdown(~s(<img src="//evil.example/x.gif">))

      refute html =~ "<img"
      assert html =~ ">//evil.example/x.gif</a>"
    end

    test "the alt text is escaped on its way into the link" do
      html =
        Markdown.render_markdown(
          ~s|<img src="https://evil.example/x.png" alt="<script>alert(1)</script>">|
        )

      refute html =~ "<script"
      assert html =~ "&lt;script&gt;"
    end

    test "this site's own images and Giphy's are shown" do
      for src <- [
            "/files/x.png",
            "https://media2.giphy.com/media/a/giphy.gif",
            "https://i.giphy.com/a.gif"
          ] do
        assert Markdown.render_markdown("![](#{src})") =~ ~s(<img src="#{src}")
      end
    end

    test "Giphy over plain http is not Giphy" do
      refute Markdown.render_markdown("![](http://media2.giphy.com/a.gif)") =~ "<img"
    end

    # A browser reads `\\` as `/`, drops tab, CR and LF and skips leading
    # spaces; `URI.parse/1` does none of that and saw a path on this site.
    test "an address a browser reads as another site's is not shown" do
      for src <- [
            "/\\evil.example/p.png",
            "\\\\evil.example\\p.png",
            "/\t/evil.example/p.png",
            " //evil.example/p.png",
            "https://evil.example\\@media.giphy.com/x.gif",
            "https://media.giphy.com@evil.example/x.gif"
          ] do
        html = Markdown.render_markdown(~s(<img src="#{src}">))

        refute html =~ "<img", "shown: #{inspect(src)}"
      end
    end

    test "a Giphy address with a user part, a backslash or a control character is not Giphy" do
      assert PhoenixKitComments.giphy_url?("https://media.giphy.com/media/a/giphy.gif")

      for url <- [
            "https://user@media.giphy.com/x.gif",
            "https://evil.example\\@media.giphy.com/x.gif",
            "https://media.giphy.com/x.gif\n"
          ] do
        refute PhoenixKitComments.giphy_url?(url), "accepted: #{inspect(url)}"
      end
    end

    test "giphy_url?/1 refuses lookalike hosts and non-binary input" do
      # The cases a refactor of the ends_with? check would most likely break.
      for url <- [
            "https://giphy.com.evil.example/x.gif",
            "https://notgiphy.com/x.gif",
            "https://evilgiphy.com/x.gif",
            "https://media.giphy.com.evil.example/x.gif"
          ] do
        refute PhoenixKitComments.giphy_url?(url), "accepted: #{inspect(url)}"
      end

      for term <- [nil, 42, :giphy, %{}, ["https://media.giphy.com/x.gif"]] do
        refute PhoenixKitComments.giphy_url?(term), "accepted: #{inspect(term)}"
      end
    end

    test "text that only mentions an image tag is left alone" do
      assert Markdown.render_markdown("use `<img>` for pictures") =~ "&lt;img&gt;"
    end
  end
end
