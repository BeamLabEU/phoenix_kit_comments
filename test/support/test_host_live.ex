defmodule PhoenixKitComments.Test.HostLive do
  @moduledoc """
  A minimal host page that embeds `CommentsComponent`, the way a consuming
  application does.

  The admin LiveViews in `test/integration/` cover the moderation screens.
  They cannot cover the component: it is a `live_component` with its own
  event handlers, and its riskiest behaviour — the module kill switch, the
  viewer's role, and which parts of a submitted payload are allowed to reach
  `comment.metadata` — only exists inside a host. Without a host page, those
  paths had no test at all, which is how a client-supplied metadata key that
  links a comment to somebody else's record went unnoticed.

  `:decoration_keys` is passed through from the URL so a test can host the
  component the way core's MediaCanvasViewer does (declaring
  `"annotation_uuid"`) or the way a host that declares nothing does.
  """
  use Phoenix.LiveView, layout: {PhoenixKitComments.Test.Layouts, :app}

  alias PhoenixKitComments.Web.CommentsComponent

  # What a host's own live session does under a nonce Content-Security-Policy:
  # the page's nonces, restored in the connected process.
  on_mount(PhoenixKitWeb.CSP)

  @impl true
  def mount(params, _session, socket) do
    decoration_keys =
      case params["decoration_keys"] do
        nil -> []
        "" -> []
        csv -> String.split(csv, ",")
      end

    {:ok,
     socket
     |> assign(:resource_uuid, params["resource_uuid"])
     |> assign(:decoration_keys, decoration_keys)
     |> assign(:current_user, socket.assigns[:phoenix_kit_current_user])
     # Passed like a host that already holds the viewer's scope; without it
     # the component builds one from the database for a user the tests never
     # granted anything.
     |> assign(:pk_scope, socket.assigns[:phoenix_kit_current_scope])
     # `?no_scope=1` embeds the component WITHOUT `pk_scope`, the way the CRM
     # and projects hosts do, so it builds the viewer's scope itself.
     |> assign(:no_scope, params["no_scope"] == "1")
     # `?second_thread=<uuid>` embeds a second thread on the same page, the
     # way a host listing several records with their comments does.
     |> assign(:second_thread, params["second_thread"])
     # `?composer=bottom` puts the box at the bottom (a chat-like thread).
     |> assign(:composer_position, if(params["composer"] == "bottom", do: :bottom, else: :top))
     # `?likes=off` is a host that turned reactions off (`show_likes`).
     |> assign(:show_likes, params["likes"] != "off")
     # `?open=1`: the editor shown from the first render (`composer_start_open`).
     |> assign(:start_open, params["open"] == "1")
     # `?acting=person|both|organization|by_viewer|raises|junk`: the
     # `acting_person` attr. Absent, the attr is not passed at all — the
     # host that has never heard of it.
     |> assign(:acting_attrs, acting_attrs(params["acting"]))
     # `?transform=short|raises|junk|throws|exits|shrinks|picks`: the `text_transform` attr, merged
     # into the same attrs map. Absent, the attr is not passed.
     |> update(:acting_attrs, &Map.merge(&1, transform_attrs(params["transform"])))
     # `?project=on|default_on|raises|exits|counts`: the `project_attribution`
     # attr ("Post as Acme"). Absent, the attr is not passed.
     |> update(:acting_attrs, &Map.merge(&1, project_attrs(params["project"])))
     # `?mentions=plain|people`: the plain textarea, for `people` without `#`.
     |> update(:acting_attrs, &Map.merge(&1, mention_attrs(params["mentions"])))
     |> assign(:comments_updated, nil)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <div id="host-status">{inspect(@comments_updated)}</div>
      <div id="first-thread">
      <.live_component
        :if={!@no_scope}
        module={CommentsComponent}
        id="test-thread"
        resource_type="test_resource"
        resource_uuid={@resource_uuid}
        composer_position={@composer_position}
        composer_start_open={@start_open}
        show_likes={@show_likes}
        current_user={@current_user}
        pk_scope={@pk_scope}
        decoration_keys={@decoration_keys}
        {@acting_attrs}
      />
      <.live_component
        :if={@no_scope}
        module={CommentsComponent}
        id="test-thread"
        resource_type="test_resource"
        resource_uuid={@resource_uuid}
        composer_position={@composer_position}
        show_likes={@show_likes}
        current_user={@current_user}
        decoration_keys={@decoration_keys}
        {@acting_attrs}
      />
      </div>
      <div :if={@second_thread} id="second-thread">
        <.live_component
          module={CommentsComponent}
          id="test-thread:2"
          resource_type="test_resource"
          resource_uuid={@second_thread}
          current_user={@current_user}
          pk_scope={@pk_scope}
        />
      </div>
    </div>
    """
  end

  defp acting_attrs(nil), do: %{}
  defp acting_attrs("person"), do: %{acting_person: :person}
  defp acting_attrs("both"), do: %{acting_person: :both}
  defp acting_attrs("organization"), do: %{acting_person: :organization}
  defp acting_attrs("by_viewer"), do: %{acting_person: &__MODULE__.acting_by_viewer/2}
  defp acting_attrs("raises"), do: %{acting_person: fn _comment, _scope -> raise "host bug" end}
  defp acting_attrs("junk"), do: %{acting_person: fn _comment, _scope -> :everything end}

  defp mention_attrs(nil), do: %{}
  defp mention_attrs("plain"), do: %{rich_text: false}
  defp mention_attrs("people"), do: %{rich_text: false, mention_records: false}

  defp transform_attrs(nil), do: %{}
  defp transform_attrs("short"), do: %{text_transform: &__MODULE__.short_refs/2}
  defp transform_attrs("raises"), do: %{text_transform: fn _stage, _text -> raise "host bug" end}
  defp transform_attrs("junk"), do: %{text_transform: fn _stage, _text -> :junk end}
  defp transform_attrs("picks"), do: %{text_transform: &__MODULE__.short_picks/2}
  defp transform_attrs("throws"), do: %{text_transform: fn _stage, _text -> throw(:nope) end}
  defp transform_attrs("exits"), do: %{text_transform: fn _stage, _text -> exit(:gone) end}
  # Whatever is written is stored as "short": only a host that was asked.
  defp transform_attrs("shrinks"), do: %{text_transform: &__MODULE__.shrink/2}

  defp project_attrs(nil), do: %{}
  defp project_attrs("on"), do: project_voice(fn _uuid -> true end, false)
  defp project_attrs("default_on"), do: project_voice(fn _uuid -> true end, true)
  defp project_attrs("raises"), do: project_voice(fn _uuid -> raise "host bug" end, false)
  defp project_attrs("exits"), do: project_voice(fn _uuid -> exit(:gone) end, false)
  defp project_attrs("counts"), do: project_voice(&__MODULE__.counted_verify/1, false)

  defp project_voice(verify, default_on) do
    %{
      project_attribution: %{
        project_uuid: project_uuid(),
        label: "Acme",
        verify: verify,
        default_on: default_on
      }
    }
  end

  @doc "The project a `?project=` host lets its members speak for."
  def project_uuid, do: "0190c000-0000-7000-8000-0000000000b2"

  @doc """
  A `verify` that reports each call to the process registered as
  `:project_voice_test`, so a test can count how often the host is asked.
  """
  def counted_verify(user_uuid) do
    if pid = Process.whereis(:project_voice_test), do: send(pid, {:verify_called, user_uuid})
    true
  end

  @doc "The uuid `short_refs/2` writes `#REF-1` as."
  def ref_uuid, do: "0190c000-0000-7000-8000-0000000000a1"

  @doc """
  A host whose records have short names: `#REF-1` typed in a box is stored as
  the full mention token, and the token is shown as `#REF-1` again in an edit
  box (`text_transform`).
  """
  def short_refs(:write, text),
    do: String.replace(text, "#REF-1", "#[test_resource:#{ref_uuid()}|REF-1]")

  def short_refs(:edit, text),
    do: String.replace(text, "#[test_resource:#{ref_uuid()}|REF-1]", "#REF-1")

  @doc "Stores whatever is written as `short`."
  def shrink(:write, _text), do: "short"
  def shrink(_stage, text), do: text

  @doc "Shows every picked person as `@picked` (a pick goes into an edit box)."
  def short_picks(:edit, "@[" <> _), do: "@picked"
  def short_picks(_stage, text), do: text

  @doc """
  A host's per-viewer rule: staff (here, whoever holds
  `comments.moderate_all`) see the organization and the person, everyone
  else the person.
  """
  def acting_by_viewer(_comment, %PhoenixKit.Users.Auth.Scope{cached_permissions: permissions}) do
    if MapSet.member?(permissions, "comments.moderate_all"), do: :both, else: :person
  end

  def acting_by_viewer(_comment, _scope), do: :person

  # A host re-render with no new data — the cheapest way for a test to make
  # the component's `update/2` run again, which is what a settings change
  # elsewhere relies on to take effect.
  @impl true
  def handle_event("host_refresh", _params, socket) do
    {:noreply, assign(socket, :comments_updated, :refreshed)}
  end

  # A host that moves the box while the thread is open.
  def handle_event("host_composer", %{"position" => position}, socket) do
    {:noreply,
     assign(socket, :composer_position, if(position == "bottom", do: :bottom, else: :top))}
  end

  @impl true
  def handle_info({:comments_updated, payload}, socket) do
    {:noreply, assign(socket, :comments_updated, payload)}
  end

  def handle_info(_message, socket), do: {:noreply, socket}
end
