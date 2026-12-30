defmodule PhoenixKitComments.Web.CommentsComponent do
  @moduledoc """
  Reusable LiveComponent for displaying and managing comments on any resource.

  ## Usage

      <.live_component
        module={PhoenixKitComments.Web.CommentsComponent}
        id={"comments-\#{@post.uuid}"}
        resource_type="post"
        resource_uuid={@post.uuid}
        current_user={@current_user}
      />

  ## Required Attrs

  - `id` - Unique component ID. It becomes part of the rich-text editors'
    ids (`"pk-comments:<id>:…"`), so keep it a string.
  - `resource_type` - String identifying the resource type (e.g., "post")
  - `resource_uuid` - UUID of the resource
  - `current_user` - The viewer's user struct, or `nil` for an anonymous
    reader (who can read, but not post or react). A misspelt attr reads as
    `nil` too, so a signed-in viewer seeing "Sign in to post a comment" is
    the first thing to check.

  ## Optional Attrs

  Every attr is remembered across updates, so a partial `send_update` only
  needs the keys it changes.

  - `enabled` - An additional host off switch. Defaults to the module's
    `comments_enabled` setting, read on every update; `true` still respects
    that setting.
  - `show_likes` - Show like/dislike buttons, and accept reactions
    (default: `true`). `false` refuses the events too, not only the buttons.
  - `title` - Section title (default: "Comments").
  - `show_title` - Render the title line (default: `true`).
  - `collapsible` - Turn the title line into a disclosure toggle for the
    whole thread (default: `false`).
  - `initial_collapsed` - Its starting state when `collapsible` (default:
    `false`). The reader's toggle is kept for the life of the component.
  - `rich_text` - Use the rich-text (Leaf) editor in the composer
    (default: the `comments_rich_text` setting, which defaults to `true`,
    read on every update). A host's `true`/`false` wins over the setting.
    Pass `false` to force the plain `<textarea>` — useful when the host
    hasn't registered Leaf's JS hook, since the Leaf editor otherwise hangs
    on its loading text with no server-side error. See the README's
    "JavaScript wiring" section.
  - `editor_mode` - The Leaf editor's mode (`:visual`, `:hybrid`,
    `:markdown`, `:html`). Defaults to the site's editor setting; Leaf
    honours it on its first render only.
  - `composer_position` - Where the "Write comment" box renders: `:top`
    (default), `:bottom`, `:both`, or `nil` for none — a read-only thread:
    no box, no Reply, and posting is refused. Editing or deleting one's own
    comment still works.
  - `composer_start_open` - Show the editor itself at the main position
    from the first render instead of a "Write comment" button that loads it
    on a click (default: `false`). It stays open after a post or a cancel;
    while a reply box is open, the reply has it.
  - `order` - Which way the top-level comments run: `:auto` (default) puts
    a new comment next to the box — newest first, except with the box at
    the `:bottom`, where the oldest come first and the thread follows the
    newest like a chat. `:newest_first` / `:oldest_first` fix it. Replies
    always keep the order they were written in.
  - `pk_scope` - The viewer's `PhoenixKit.Users.Auth.Scope`. A host that
    passes it OWNS it and must send the current one with each update: it is
    what edit/delete rights are decided against, including at event time.
    Without it the component builds the viewer's scope from the database
    (once per update for rendering, and afresh for every write).
  - `acting_person` - What the header shows for a comment a person wrote
    while acting for an organization (see "The person behind an
    organization" below): `:organization` (default) the organization's name,
    as before; `:person` the person's name and face; `:both`
    "Organization · via Person". Or a function `(comment, scope -> mode)`,
    asked per comment with the viewer's scope (`pk_scope`, or the one built
    here; `nil` for an anonymous viewer), for a thread different sides read.
  - `mentions_on` - Offer the @/# mention typeahead (default: whether
    core's `PhoenixKit.Mentions` is available and on). On the plain textarea
    through core's `MentionInput` hook; in the rich (Leaf) editor through
    Leaf's suggestion popup, answered by this component — which needs a
    Leaf with `notify` (0.11+). An older Leaf offers no mentions in the rich
    editor. Who can be mentioned in a thread is its resource handler's to
    limit (`c:PhoenixKitComments.ResourceHandler.mentionable/1`). In a thread
    with such a rule, or with `mention_records={false}`, this component also
    answers the plain textarea's search; in any other thread the page does
    (`use PhoenixKit.Mentions.Live`). That needs a core with
    `PhoenixKit.Mentions.Live.answer/2`; on an older one the plain textarea
    of such a thread offers no mentions.
  - `mention_records` - `false` offers people (`@`) without records (`#`)
    in this thread (default: `true`).
  - `mention_people` - People to offer first after `@` in the rich editor,
    in the host's order: `[%{uuid: user_uuid, title: name, subtitle: nil |
    text}]` (the task's people, then the project's members, say), each with
    an optional `avatar: %{url: url | nil, initials: text}`. Narrowed
    by what is typed; core's search fills in the rest, each person once.
    They are offered as given — pass only people the viewer may see.
  - `mention_warning` - `(user_uuid -> nil | message)`: the host's word on a
    person the draft mentions who will not hear of it ("can't open this
    project"). Each message shows under the composer while that draft is
    being written. A raise or exit from it counts as no warning.
  - `text_transform` - `(stage, text -> text)`: the host's rewrite of what
    people write in this thread's boxes. `:write` is applied to the text of
    a new comment, a reply or an edit as it is submitted, before it is
    checked and stored; `:edit` to the stored text an edit box opens on and
    to the value a `@` / `#` pick inserts in the rich editor. A host whose
    records have short names uses it to let people type and read `#ACME-42`
    while the stored text keeps the full mention token. The two must be
    inverses: what `:edit` shows, `:write` must turn back into the stored
    text. Anything but a string back, a raise, a throw or an exit leaves the
    text as it was. The length limit is checked on the text `:write`
    answers, the stored one, while the composer's counter counts what is
    typed: a transform that lengthens text can have a comment refused as too
    long under a counter that reads below the limit. Text already over the
    limit as typed is refused without `:write` being called. Not applied to
    `create_comment/4` / `update_comment/3` called directly: such a caller
    rewrites its own text.
  - `withhold_mention_titles` - Set on PUBLIC pages: a `#[type:uuid]`
    mention of a record the reader cannot open renders without its title
    (default: `false`). Nothing validates mention tokens on write, so a
    hand-typed token would otherwise print the current title of an internal
    record to anyone reading the page.
  - `project_attribution` - Lets a person post AS a project:
    `%{project_uuid: uuid, label: "Acme", verify: (user_uuid -> boolean),
    default_on: boolean}`. The "Post as Acme" checkbox renders only when
    `verify` says yes, and `verify` is asked again at submit; a refused
    claim posts as the person. The row keeps the real author in `user_uuid`.
    `nil` (the default) means nobody can speak for anything.
  - `comment_decorations` - A label rendered above a comment's body, keyed
    by one of its metadata fields:
    `%{"annotation_uuid" => %{"<value>" => %{label: "Sky shot", on_save: :renamed}}}`.
    `on_save: nil` is read-only; an atom makes the label editable and is
    sent back to the host (see `parent_module`). The first matching
    decoration wins.
  - `decoration_keys` - The metadata KEYS this host decorates with, as a
    static list (`["annotation_uuid"]`). A client may never write these: the
    link between a comment and one of the host's records is the host's to
    make, server-side. `comment_decorations` alone is not enough, because it
    is built from data and is empty until there is something to label —
    declare the keys.
  - `parent_module` / `parent_id` - The component that receives a decoration
    edit, as `send_update(parent_module, id: parent_id, action: on_save,
    metadata_key: key, metadata_value: value, label: new_label, actor_uuid:
    uuid)`. The label is trimmed and capped at 200 characters. This
    component authorises the COMMENT (its author, or a moderator of the
    record); whether `actor_uuid` may rename the host's record is the host's
    to decide.

  To reload the thread from a host (after a change the component did not
  make, such as a `PhoenixKitComments.subscribe/2` broadcast), send it
  `loaded?: false`:

      send_update(PhoenixKitComments.Web.CommentsComponent, id: "comments", loaded?: false)

  ## Slots

  - `:form_extras` - Custom markup rendered inside the new-comment form. Use it to
    inject parent-project inputs whose names are `metadata[<key>]`; their values are
    merged into `comment.metadata` on submit. The `"giphy"` key is reserved for the
    built-in Giphy picker, and any key listed in `decoration_keys` is dropped —
    a client may not claim the link between a comment and one of your records.
    Make that link server-side, in your own `create_comment/4` call. At most
    50 keys are kept, of up to 100 characters, with values no longer than the
    comment length limit; the rest is dropped.

        <:form_extras>
          <input type="color" name="metadata[box_color]" value="#ff5555" />
        </:form_extras>

    The form is re-rendered while the comment is typed, and LiveView then
    sets every input that does not have the focus back to the `value` (or
    `checked`) the server rendered. Render an input from your own state, or
    put the inputs in a `phx-update="ignore"` container with a stable `id`,
    or what the person chose is gone by the time they press Post.

  ## The person behind an organization

  In a session where a person acts for a managed organization, `current_user`
  is the organization's account and the person is
  `Scope.acting_user_uuid(scope)`. A comment written there keeps the
  organization as its author (`user_uuid`, `author_display_name`) and also
  records the person: `acting_user_uuid` and their name as it read then,
  `acting_display_name`. The person is read at submit from `pk_scope` when
  the host passes one for the same account, otherwise from `current_user`'s
  `acting_user_uuid`. The activity entries of a create, an edit and a delete
  made here carry the person too (and `impersonated_by_uuid` from a host
  `pk_scope`), as core's `PhoenixKitWeb.Actor.opts/1` gives them.

  `acting_person` decides what a reader sees:

      acting_person={fn _comment, scope ->
        if MyApp.staff?(scope), do: :both, else: :person
      end}

  A function that raises, or answers anything but the three modes, shows the
  organization. A comment with no recorded person (every comment from before
  0.10.0, and one written in a person's own session) and a comment posted as
  a project always show as they did. Who may edit or delete is unchanged:
  the organization's account, so any of its people.

  ## Parent Notifications

  After create/edit/delete, sends to the parent LiveView:

      {:comments_updated, %{resource_type: "post", resource_uuid: uuid, action: :created | :updated | :deleted}}

  The same message (plus `action: :reaction`) arrives over PubSub for
  changes made elsewhere — `PhoenixKitComments.subscribe/2` — so one
  `handle_info` clause covers both. A host rendering a preview or count of
  the resource's comments should reload on ANY action rather than matching
  a subset.
  """

  use PhoenixKitWeb, :live_component
  # Rebind gettext macros to the comments module's own catalogs (priv/gettext).
  use Gettext, backend: PhoenixKitComments.Gettext

  import PhoenixKitWeb.Components.Core.Icon
  import PhoenixKitWeb.Components.Core.TimeDisplay, only: [time_ago: 1]
  import PhoenixKitWeb.Components.Core.UserInfo, only: [user_avatar: 1]
  import PhoenixKitComments.Web.Markdown, only: [comment_markdown_styles: 1]

  alias Phoenix.HTML.Safe
  alias Phoenix.LiveView.JS
  alias PhoenixKit.Mentions.Token
  alias PhoenixKit.Modules.Storage
  alias PhoenixKit.Modules.Storage.URLSigner
  alias PhoenixKit.Users.Auth
  alias PhoenixKit.Users.Auth.Scope
  alias PhoenixKit.Users.Auth.User
  alias PhoenixKit.Utils.Routes
  alias PhoenixKitComments.Comment
  alias PhoenixKitComments.Web.Markdown
  alias PhoenixKitWeb.Actor
  alias PhoenixKitWeb.Components.Core.AudioRecorder
  alias PhoenixKitWeb.Components.Core.UserInfo

  require Logger

  @bytes_per_mb 1024 * 1024

  # Leaf is an optional dep. When present, the comment form swaps
  # textareas for `<.live_component module={Leaf}>`. Without leaf
  # installed, the form falls back to plain textareas with no
  # behavior change. `@compile {:no_warn_undefined, [Leaf]}` keeps
  # dialyzer / compiler quiet in the leaf-absent build; runtime
  # behavior is guarded by `leaf_available?/0`.
  @compile {:no_warn_undefined, [Leaf]}

  # The modes Leaf's `:mode` attr accepts, and the one Leaf itself
  # defaults to. Anything outside this list must never reach Leaf —
  # its mode clauses have no catch-all.
  @leaf_editor_modes [:visual, :hybrid, :markdown, :html]
  @default_editor_mode :hybrid

  @impl true
  def mount(socket) do
    max_size_mb = PhoenixKitComments.get_max_attachment_size_mb()
    max_entries = PhoenixKitComments.get_max_attachments()

    {:ok,
     socket
     |> assign(:comments, [])
     # Each comment's body as this viewer reads it, rendered once per load
     # (`render_bodies/1`), not once per comment on every re-render.
     |> assign(:rendered_bodies, %{})
     |> assign(:loaded?, false)
     |> assign(:reply_to, nil)
     # nil | :top | :bottom — which placement (see composer_position)
     # currently has the open compose form. At most one is open at a
     # time so the Leaf editor id + the single :attachment upload input
     # never render twice.
     |> assign(:composer_open_at, nil)
     |> assign(:new_comment, "")
     # The "Post as <project>" box as the person left it: nil until they
     # touch it (the host's `default_on` then decides), else a boolean.
     # Kept here because the composer is re-rendered on every draft change
     # and LiveView sets an unfocused checkbox back to what the server
     # rendered — a tick made before typing was gone by the time of Post.
     |> assign(:post_as_project, nil)
     |> assign(:editing_uuid, nil)
     |> assign(:editing_content, "")
     # The component's one message area: nil or `{place, kind, message}`
     # (`put_notice/4`). Not a flash — a LiveComponent's flash reaches the
     # page only when it navigates, and this one never does.
     |> assign(:notice, nil)
     # Per-decoration inline-edit state. The uuid is a
     # `{metadata_key, comment_uuid}` tuple (or nil) so two different
     # decoration kinds on the same comment don't collide.
     |> assign(:editing_decoration_uuid, nil)
     |> assign(:editing_decoration_value, "")
     |> assign(:giphy_open?, false)
     |> assign(:giphy_query, "")
     |> assign(:giphy_results, [])
     |> assign(:giphy_selected, nil)
     |> assign(:giphy_searching?, false)
     |> assign(:attach_menu_open?, false)
     |> assign(:liked_comment_uuids, MapSet.new())
     |> assign(:disliked_comment_uuids, MapSet.new())
     |> assign(:expanded_comments, MapSet.new())
     |> assign(:max_attachments, max_entries)
     |> assign(:max_attachment_size_mb, max_size_mb)
     |> allow_upload(:attachment,
       accept: PhoenixKitComments.Attachments.accept(),
       max_entries: max_entries,
       max_file_size: max_size_mb * @bytes_per_mb
     )}
  end

  # Leaf's own messages, when it can address this component (`notify`, Leaf
  # 0.11): every editor here then reports to the thread directly, so a host
  # that never wired `forward_leaf_event/2` still posts what was typed, and
  # the `@` / `#` popup has somewhere to ask. Only this thread's editors are
  # taken; anything else — a message for an editor that is gone, a kind
  # Leaf adds later — is dropped, since an unmatched clause here would take
  # the host's page down.
  @impl true
  def update(%{leaf: message}, socket) do
    {:ok, socket |> handle_leaf(message) |> put_thread_ctx()}
  end

  # Leaf content forwarded from a host LV via `forward_leaf_event/2`.
  # `:draft` updates the new-comment / reply assign; `:edit` updates
  # the inline-edit assign. Either way the next form submit reads
  # from socket.assigns instead of params (Leaf doesn't bubble
  # form-collectable elements to the parent form). Visual mode escapes
  # the token's `[` on the way out; both assigns undo that, the same
  # as `handle_leaf/2`, or a picked mention is stored as text and
  # pings nobody. The host's mention warnings read the same text.
  @impl true
  def update(%{leaf_content_changed: %{kind: kind, content: content}}, socket)
      when kind in [:draft, :reply] do
    {:ok, socket |> put_draft(unescape_mention_tokens(content)) |> put_thread_ctx()}
  end

  def update(%{leaf_content_changed: %{kind: :edit, content: content}}, socket) do
    {:ok,
     socket |> assign(:editing_content, unescape_mention_tokens(content)) |> put_thread_ctx()}
  end

  # Core's recorder (`errors={:notify}`, `target={@myself}`) reports what went
  # wrong before the clip reached the upload; the upload's own errors (too many
  # files, too large) show in the staged list like any other file's.
  def update(%{audio_recorder_error: {_recorder_id, reason}}, socket) do
    {:ok,
     socket
     |> put_notice(:composer, :error, AudioRecorder.error_message(reason))
     |> put_thread_ctx()}
  end

  def update(assigns, socket) do
    {:ok, socket |> update_attrs(assigns) |> put_thread_ctx()}
  end

  # What a comment body's rendering depends on besides the comment itself.
  @body_inputs [:current_user, :pk_scope, :withhold_mention_titles]

  defp update_attrs(socket, assigns) do
    socket =
      socket
      |> assign(assigns)
      |> reset_on_new_resource()
      # Defaults to the MODULE's own switch, not to `true`. An admin turning
      # comments off in settings expects that to reach embedded threads; with
      # a hardcoded default it only reached the admin pages, and every host
      # that embedded this component without passing `enabled=` kept taking
      # writes. A host attr still wins, as an additional off switch.
      #
      # Re-read on EVERY update rather than `assign_new`, like the three
      # settings reads below it: `assign_new` samples the setting once and
      # the `@write_events` gate then consults that frozen copy forever, so
      # a thread that was open when the admin flipped the switch went on
      # accepting writes until its next full mount — which is precisely the
      # case the gate exists for. A host's own `enabled=` is remembered
      # separately so a partial `send_update` that omits it cannot
      # accidentally re-enable a thread the host turned off.
      |> then(&assign(&1, :host_enabled, Map.get(assigns, :enabled, &1.assigns[:host_enabled])))
      |> then(&assign(&1, :enabled, effective_enabled(&1.assigns.host_enabled)))
      |> assign_new(:show_likes, fn -> true end)
      |> assign_new(:title, fn -> gettext("Comments") end)
      # Rich-text (Leaf) editor opt-out. The host's own `rich_text=` wins and
      # is remembered like `enabled=`; without one, the `comments_rich_text`
      # setting is read on every update, so an admin turning Leaf off (the
      # fix for a host whose Leaf hook hangs) reaches threads already open.
      # The effective `:leaf_editor?` below also requires Leaf to be loaded.
      |> then(
        &assign(&1, :host_rich_text, Map.get(assigns, :rich_text, &1.assigns[:host_rich_text]))
      )
      |> then(&assign(&1, :rich_text, effective_rich_text(&1.assigns.host_rich_text)))
      # See the moduledoc: a public page sets this, because nothing validates
      # mention tokens on write.
      |> assign_new(:withhold_mention_titles, fn -> false end)
      # nil — the default — means the control never renders and nobody can
      # claim to speak for anything.
      |> assign_new(:project_attribution, fn -> nil end)
      # The @/# typeahead: core's `MentionInput` hook on the plain textarea,
      # Leaf's own suggestion popup in the rich editor (never both — a second
      # key listener fighting Leaf for the caret eats keystrokes).
      |> assign_new(:mentions_on, fn -> mentions_available?() end)
      |> assign_new(:mention_records, fn -> true end)
      |> assign_textarea_mentions()
      # The host's people to offer first after `@` (the task's people, then
      # the project's members, say), in order: `[%{uuid, title, subtitle}]`.
      # Everyone else comes from core's search below them.
      |> assign_new(:mention_people, fn -> nil end)
      # `(user_uuid -> nil | message)`: the host's word on whether a person
      # mentioned in the draft will hear of it ("Anna can't open this
      # project, so she won't be told."). Shown under the composer.
      |> assign_new(:mention_warning, fn -> nil end)
      # `(stage, text -> text)`, see the moduledoc; nil rewrites nothing.
      |> assign_new(:text_transform, fn -> nil end)
      # `{draft, [message]}`: the warnings and the draft they were worked out
      # for. Shown only while that is still the draft, so a posted, cancelled
      # or replaced draft takes its warnings with it (`mention_warnings/1`).
      |> assign_new(:mention_warnings, fn -> nil end)
      # Built ONCE per render, not per comment: resolving a mention needs a
      # scope (permissions, not just a uuid), and Scope.for_user/1 reads the
      # database — doing it inside the comment loop would be one query per
      # comment on every page.
      |> assign_new(:pk_scope, fn -> nil end)
      # What the header shows for a comment written for an organization;
      # see the moduledoc. The default is what every thread showed before.
      |> assign_new(:acting_person, fn -> :organization end)
      # Header presentation. `show_title` renders the
      # "{title} ({count})" line; `collapsible` turns that line into a
      # disclosure toggle for the whole body; `initial_collapsed` is the
      # starting state (ephemeral — see :collapsed? seed below). All
      # default to today's behavior (title shown, not collapsible,
      # expanded).
      |> assign_new(:show_title, fn -> true end)
      |> assign_new(:collapsible, fn -> false end)
      |> assign_new(:initial_collapsed, fn -> false end)
      # Where the "Write comment" composer renders: :top (default),
      # :bottom, or :both. Bottom is off by default.
      |> assign_new(:composer_position, fn -> :top end)
      |> assign_new(:composer_start_open, fn -> false end)
      |> assign_new(:draft_seq, fn -> 0 end)
      # Which way the comments run: `:auto` (default) puts a new comment
      # next to the box it was written in — a box on top lists the newest
      # first, a box at the bottom the oldest first (a chat), a box at both
      # ends newest first (the top one is the main one). `:newest_first` /
      # `:oldest_first` fix it. Only the comments themselves turn round:
      # each one's replies stay in the order they were written.
      |> assign_new(:order, fn -> :auto end)
      |> assign_new(:form_extras, fn -> [] end)
      |> assign_new(:current_user, fn -> nil end)
      # Shapes and contracts of the next four are in the moduledoc. In short:
      # the registry is built from data (empty until there is anything to
      # label), the KEYS a client must never write are a static declaration
      # (`decoration_keys/1`), and a decoration edit is sent to the parent
      # with the actor, because metadata is not proof of anything — the host
      # owns the record and decides.
      |> assign_new(:comment_decorations, fn -> %{} end)
      |> assign_new(:decoration_keys, fn -> [] end)
      |> assign_new(:parent_module, fn -> nil end)
      |> assign_new(:parent_id, fn -> nil end)
      # Derive from the RESOLVED socket value (kept across updates by the
      # assign_new above), NOT the incoming `assigns`. A partial
      # `send_update` that omits `:current_user` — e.g. a parent poking
      # `loaded?: false` to refresh the thread (MediaCanvasViewer does this
      # when an annotation is drawn) — would otherwise read nil and flip
      # the composer to "Sign in to post a comment" for a logged-in user.
      |> then(&assign(&1, :can_post?, &1.assigns.current_user != nil))
      # A host that passes `pk_scope` owns it and sends the current one with
      # each update. One that does not gets a scope built here from the
      # database once per update for rendering. Every write event builds
      # its own (`event_scope/1`), so a revoked grant stops the next click.
      |> assign(
        :host_pk_scope?,
        socket.assigns[:host_pk_scope?] == true or is_map(assigns[:pk_scope])
      )
      |> then(&assign(&1, :pk_scope, render_scope(&1.assigns)))
      # Match core's person chips. A Gravatar URL contains an email hash.
      |> then(&assign(&1, :gravatar?, Scope.has_module_access?(&1.assigns.pk_scope, "users")))
      # Whether the viewer moderates THIS record (every comment here is on
      # it) — the moderation page's rule, not the Owner/Admin role. What
      # the viewer SEES; `do_delete_comment/2` re-checks for real.
      |> then(
        &assign(
          &1,
          :viewer_moderates?,
          viewer_moderates?(
            &1.assigns[:pk_scope],
            &1.assigns[:resource_type],
            &1.assigns[:resource_uuid]
          )
        )
      )
      # `acting_person` with what a function needs to answer: the viewer's
      # scope. One value, so a comment reads it from the thread context.
      |> then(&assign(&1, :acting_view, acting_view(&1.assigns)))
      |> assign(:giphy_enabled?, PhoenixKitComments.giphy_enabled?())
      |> assign(:attachments_enabled?, PhoenixKitComments.attachments_enabled?())
      |> assign(:max_length, PhoenixKitComments.get_max_length())
      # A reply to a comment at `max_depth - 1` is refused on save
      # (`validate_depth/1`), so Reply is not offered there.
      |> assign(:max_depth, PhoenixKitComments.get_max_depth())
      # Whether "Post as <project>" is offered: the host's `verify`, asked
      # once per update, not once per render of the composer (every draft
      # keystroke). `resolve_attribution/2` asks again at submit.
      |> then(&assign(&1, :project_voice?, project_voice_offered?(&1.assigns)))
      |> assign_editor_flags()
      # Site-wide default editor mode (admin-set under Settings → Content
      # Editor); passed to every Leaf instance this component renders.
      # Seeded once: Leaf only honours `:mode` on its first render, so
      # re-reading the setting on every update/2 would cost a settings
      # lookup per parent re-render and change nothing on screen.
      |> assign_new(:editor_mode, &default_editor_mode/0)

    # Seed collapse state once from initial_collapsed, then leave it
    # alone. assign_new only fires when :collapsed? is absent, so the
    # user's toggle survives later update/2 + send_update passes
    # (ephemeral within the component's lifetime, host sets the start).
    socket = assign_new(socket, :collapsed?, fn -> socket.assigns.initial_collapsed end)

    reload? = reload_comments?(socket)

    socket =
      if reload? do
        socket |> load_comments() |> assign(:loaded?, true)
      else
        socket
      end

    # Reaction state depends only on the loaded comments + the viewer.
    # Re-run it when comments reload or when those inputs change, rather
    # than firing two queries on every parent re-render / send_update.
    socket =
      if reload? or changed?(socket, :current_user) or changed?(socket, :show_likes) do
        load_reaction_state(socket)
      else
        socket
      end

    # The bodies are rendered for THIS reader (mentions resolve against their
    # scope), so a new reader, scope or withholding rule re-renders them even
    # when the comments themselves did not change.
    if not reload? and Enum.any?(@body_inputs, &changed?(socket, &1)),
      do: render_bodies(socket),
      else: socket
  end

  defp cancel_staged_files(socket) do
    Enum.reduce(socket.assigns.uploads.attachment.entries, socket, fn entry, acc ->
      cancel_upload(acc, :attachment, entry.ref)
    end)
  end

  # A host that keeps the component id and points it at another record
  # (`reload_comments?/1` supports exactly that) must not carry the open
  # reply box, edit form, draft, GIF or staged files over to it: they were
  # for the old record. The reply box in particular is looked up in the NEW
  # tree, where it is not, and with it open neither composer rendered.
  defp reset_on_new_resource(%{assigns: %{loaded?: true}} = socket) do
    if changed?(socket, :resource_uuid) or changed?(socket, :resource_type) do
      clear_draft_editor(socket)

      socket
      |> cancel_staged_files()
      |> update(:draft_seq, &(&1 + 1))
      |> assign(
        reply_to: nil,
        composer_open_at: nil,
        new_comment: "",
        post_as_project: nil,
        editing_uuid: nil,
        editing_content: "",
        editing_decoration_uuid: nil,
        editing_decoration_value: "",
        giphy_selected: nil,
        giphy_open?: false,
        attach_menu_open?: false,
        expanded_comments: MapSet.new()
      )
    else
      socket
    end
  end

  defp reset_on_new_resource(socket), do: socket

  defp effective_rich_text(host_value) when is_boolean(host_value), do: host_value
  defp effective_rich_text(_host_value), do: PhoenixKitComments.rich_text_enabled?()

  # The list is stored in display order (`display_order/2`), so a host that
  # moves the box or fixes the order later gets it turned round too —
  # otherwise the old order stayed, under a scroll hook that now assumed
  # the other one.
  defp reload_comments?(socket) do
    not socket.assigns.loaded? or
      Enum.any?(
        [:resource_type, :resource_uuid, :order, :composer_position],
        &changed?(socket, &1)
      )
  end

  # What the comment list renders from, as ONE assign the list depends on.
  #
  # The list used to take the component's whole `assigns` (`ctx={assigns}`).
  # An expression that reads `assigns` itself is re-rendered on every change,
  # so each draft keystroke (`update_comment_draft`, every 150 ms; Leaf every
  # 400 ms) re-rendered every comment — markdown, mention lookups, signed
  # attachment URLs — and sent the whole list down the socket again. This
  # map holds only what a comment reads, so typing in the top or bottom box
  # leaves it equal and the list untouched. While a reply box is open it is
  # the full assigns: that box lives inside the list and must follow the
  # draft and the GIF picker. The template supplies the live uploads because
  # LiveView updates their progress outside the component event handlers.
  @thread_ctx_keys [
    :id,
    :myself,
    :can_post?,
    :composer_position,
    :viewer_moderates?,
    :gravatar?,
    :acting_view,
    :leaf_editor?,
    :leaf_notify?,
    :editor_mode,
    :mentions_on,
    :mention_records,
    :textarea_mentions,
    :max_depth,
    :expanded_comments,
    :rendered_bodies,
    :notice,
    :notice_seq
  ]

  defp put_thread_ctx(socket) do
    ctx =
      if socket.assigns[:reply_to],
        do: Map.drop(socket.assigns, [:thread_ctx, :__changed__, :uploads]),
        else: Map.take(socket.assigns, @thread_ctx_keys)

    assign(socket, :thread_ctx, ctx)
  end

  # `@enabled` used to wrap the TEMPLATE only. The component still rendered
  # its outer div, so its cid stayed live and addressable: a page already
  # open when an admin switched comments off — or a replayed push — could
  # still create, delete and react. The markup is not the control.
  #
  # Reads are left alone: hiding a thread should not make the rows
  # unreadable to code that already has them.
  #
  # `giphy_search` is in here for the second reason as much as the first: it
  # spends the HOST's Giphy quota on a client-chosen query string, so a
  # thread left open after an admin turned comments off could still bill the
  # host for searches.
  @write_events ~w(add_comment save_edit delete_comment toggle_like toggle_dislike
                   save_decoration begin_decoration_edit giphy_search)

  # Every event starts by clearing the notice, then the handler sets one as
  # needed: a message lasts until the person's next action in this thread,
  # and nothing is cleared on a timer. Typing is the exception: an error
  # ("too long", "can't be empty") stays while it is being corrected.
  @impl true
  def handle_event("update_comment_draft" = event, params, socket),
    do: event |> handle(params, socket) |> with_thread_ctx()

  # The plain textarea's `@` / `#` search (`data-mention-target`). It changes
  # nothing on the page, a notice included.
  def handle_event("pk_mention_search", params, socket),
    do: {:reply, mention_answer(socket.assigns, params), socket}

  def handle_event(event, params, socket),
    do: event |> handle(params, assign(socket, :notice, nil)) |> with_thread_ctx()

  defp with_thread_ctx({:noreply, socket}), do: {:noreply, put_thread_ctx(socket)}

  defp handle(event, params, socket) when event in @write_events do
    # Asked NOW, not read off an assign. A `phx-submit` reaches this
    # function directly: `update/2` does not run first, so `@enabled` still
    # holds whatever the last render put there. A thread that was open when
    # an admin turned comments off therefore kept accepting writes — the
    # exact case this gate exists to close.
    #
    # Permitted writes re-enter under `{:write, event}`, which this clause
    # cannot match (the guard admits only the strings), so each handler
    # stays where it is and the gate stays the single place the question is
    # asked. LiveView only ever calls this with a binary; the tagged form is
    # internal.
    if writes_enabled?(socket) do
      handle({:write, event}, params, socket)
    else
      {:noreply, put_notice(socket, :thread, :error, gettext("Comments are turned off here."))}
    end
  end

  # A read-only thread (`composer_position: nil`, what hosts pass for a
  # preview) renders no box and no Reply. The event can still be sent at the
  # component, so the markup is not the control.
  defp handle({:write, "add_comment"}, _params, %{assigns: %{composer_position: nil}} = socket),
    do: {:noreply, socket}

  defp handle({:write, "add_comment"}, _params, %{assigns: %{can_post?: false}} = socket) do
    {:noreply, put_notice(socket, :composer, :error, gettext("Sign in to post a comment"))}
  end

  defp handle({:write, "add_comment"}, params, socket) do
    # When Leaf is the editor, content lives in socket.assigns
    # (kept fresh by `:leaf_changed` messages). The form submit
    # doesn't carry Leaf's contenteditable.
    # Falls back to params for the plain-textarea path.
    comment_text =
      params
      |> Map.get("comment")
      |> case do
        nil ->
          if socket.assigns.leaf_editor?,
            do: socket.assigns.new_comment,
            else: ""

        text ->
          text
      end

    typed_text = comment_text
    comment_text = write_text(socket, typed_text)
    metadata_params = client_metadata(params, socket)

    cond do
      expanded_too_long?(typed_text, comment_text) ->
        {:noreply, put_notice(socket, :composer, :error, expanded_too_long_message(comment_text))}

      inline_image?(comment_text) ->
        {:noreply, put_notice(socket, :composer, :error, inline_image_message())}

      true ->
        create_comment_from(socket, params, comment_text, metadata_params)
    end
  end

  # A file pasted where it cannot be attached (`PhoenixKitCommentsPasteFiles`).
  # A reason code, never text from the client. Shown INSIDE the form the
  # paste landed in (`put_notice/4`), not as a flash: a LiveComponent's
  # flash reaches the page only on a push_navigate/push_patch, so a flashed
  # refusal was never seen — the paste just did nothing.
  defp handle("paste_refused", %{"reason" => reason}, socket) do
    place = if reason == "editing", do: :edit, else: :composer
    {:noreply, put_notice(socket, place, :error, paste_refused_message(reason))}
  end

  # The hook always sends a reason; anything else must not take the host
  # LiveView down with a FunctionClauseError.
  defp handle("paste_refused", _params, socket) do
    {:noreply, put_notice(socket, :composer, :error, paste_refused_message(nil))}
  end

  # Only a ref that is still staged. `cancel_upload/3` raises on any other,
  # and the ✕ is easily clicked twice — or clicked while Post is consuming
  # the entries — which took the host LiveView down.
  defp handle("cancel_upload", %{"ref" => ref}, socket) when is_binary(ref) do
    if Enum.any?(socket.assigns.uploads.attachment.entries, &(&1.ref == ref)),
      do: {:noreply, cancel_upload(socket, :attachment, ref)},
      else: {:noreply, socket}
  end

  defp handle("open_composer", params, socket) do
    # Position comes from phx-value-position on the button; default :top
    # so an older caller without the value still opens the top composer.
    position =
      case params["position"] do
        "bottom" -> :bottom
        _ -> :top
      end

    {:noreply,
     socket
     |> assign(:composer_open_at, position)}
  end

  defp handle("toggle_collapsed", _params, socket) do
    {:noreply, assign(socket, :collapsed?, not socket.assigns.collapsed?)}
  end

  # YouTube-style inline expand/collapse of a long comment body.
  defp handle("toggle_comment_expanded", %{"uuid" => uuid}, socket) do
    expanded = socket.assigns.expanded_comments

    expanded =
      if MapSet.member?(expanded, uuid),
        do: MapSet.delete(expanded, uuid),
        else: MapSet.put(expanded, uuid)

    {:noreply, assign(socket, :expanded_comments, expanded)}
  end

  # The composer form's change event: the whole form each time, so the
  # "Post as <project>" box is in it when ticked and absent when not. With
  # the Leaf editor the text arrives through `update/2` instead and only the
  # box (and a host's `form_extras`) come this way.
  defp handle("update_comment_draft", %{"comment" => text} = params, socket)
       when is_binary(text) do
    {:noreply, socket |> put_post_as_project(params) |> put_draft(text)}
  end

  defp handle("update_comment_draft", %{} = params, socket),
    do: {:noreply, put_post_as_project(socket, params)}

  defp handle("update_comment_draft", _params, socket), do: {:noreply, socket}

  defp handle("cancel_new_comment", _params, socket) do
    {:noreply,
     socket
     |> cancel_staged_files()
     |> assign(:new_comment, "")
     |> assign(:post_as_project, nil)
     |> assign(:reply_to, nil)
     |> assign(:composer_open_at, nil)
     |> assign(:giphy_selected, nil)
     |> assign(:giphy_open?, false)
     |> assign(:giphy_results, [])
     |> assign(:giphy_query, "")
     |> assign(:attach_menu_open?, false)}
  end

  defp handle("toggle_giphy_picker", _params, socket) do
    {:noreply, assign(socket, :giphy_open?, not socket.assigns.giphy_open?)}
  end

  defp handle("close_giphy_picker", _params, socket) do
    {:noreply, assign(socket, :giphy_open?, false)}
  end

  defp handle("toggle_attach_menu", _params, socket) do
    {:noreply, assign(socket, :attach_menu_open?, not socket.assigns.attach_menu_open?)}
  end

  defp handle("close_attach_menu", _params, socket) do
    {:noreply, assign(socket, :attach_menu_open?, false)}
  end

  defp handle("open_giphy_from_menu", _params, socket) do
    {:noreply,
     socket
     |> assign(:attach_menu_open?, false)
     |> assign(:giphy_open?, true)}
  end

  defp handle("noop", _params, socket), do: {:noreply, socket}

  # The notice's dismiss button. The clear itself is the one every event
  # starts with (`handle_event/3`).
  defp handle("dismiss_notice", _params, socket), do: {:noreply, socket}

  # Signed-in only. The picker never renders for a logged-out viewer, but the
  # markup is not the control: the component's cid is addressable by anyone
  # who can see the page, so an anonymous visitor could drive outbound calls
  # against the host's Giphy quota with query strings of their choosing. The
  # same question `add_comment` asks, asked here for the same reason.
  defp handle({:write, "giphy_search"}, _params, %{assigns: %{can_post?: false}} = socket) do
    {:noreply, socket}
  end

  defp handle({:write, "giphy_search"}, %{"value" => query}, socket)
       when is_binary(query) do
    # Off the LiveView process. This called out to api.giphy.com INSIDE
    # `handle_event`, so a slow or unreachable Giphy blocked every other
    # event on the page — typing, likes, replies, navigation — for the full
    # request timeout, with the UI frozen and no indication why.
    #
    # A keystroke supersedes the search in flight. `start_async` under the
    # same key only DISCARDS the earlier result — its request still runs to
    # the end against the host's quota — so the earlier task is cancelled
    # first. `cancel_async/2` unlinks before it kills, so the cancelled task
    # never reaches `handle_async/3` as an error.
    {:noreply,
     socket
     |> assign(:giphy_query, query)
     |> assign(:giphy_searching?, true)
     |> cancel_async(:giphy_search)
     |> start_async(:giphy_search, fn -> PhoenixKitComments.search_giphy(query) end)}
  end

  defp handle({:write, "giphy_search"}, _params, socket), do: {:noreply, socket}

  defp handle("select_giphy", %{"id" => gif_id}, socket) do
    case Enum.find(socket.assigns.giphy_results, &(&1["id"] == gif_id)) do
      nil ->
        {:noreply, socket}

      gif ->
        {:noreply,
         socket
         |> assign(:giphy_selected, gif)
         |> assign(:giphy_open?, false)}
    end
  end

  defp handle("remove_giphy", _params, socket) do
    {:noreply, assign(socket, :giphy_selected, nil)}
  end

  # Reactions are refused where the host turned them off (`show_likes`),
  # not only hidden: the event can be sent without the button. Named, not
  # a `"toggle_" <> _` prefix: a later write event called `toggle_…` would
  # have been silently dropped on every thread without reactions.
  defp handle({:write, event}, _params, %{assigns: %{show_likes: false}} = socket)
       when event in ["toggle_like", "toggle_dislike"],
       do: {:noreply, socket}

  defp handle({:write, "toggle_like"}, %{"id" => comment_uuid}, socket) do
    toggle_reaction(socket, comment_uuid, :like)
  end

  defp handle({:write, "toggle_dislike"}, %{"id" => comment_uuid}, socket) do
    toggle_reaction(socket, comment_uuid, :dislike)
  end

  defp handle("reply_to", %{"id" => comment_uuid}, socket) do
    # Validated against THIS thread. The delete and edit paths already check
    # that a comment belongs to the current resource; the reply path took
    # any string. A uuid from another resource was accepted by
    # `create_comment/4` (the FK is to comments, not to the resource), and
    # `get_comment_tree/3` only walks roots of this resource — so the reply
    # was stored, published and counted, and rendered in neither thread. The
    # author saw "Comment added" and their comment nowhere. A malformed uuid
    # raised CastError on submit and killed the LiveView.
    #
    # Only a viewer who may post, on a thread that is not read-only, and only
    # to a live comment: a `[removed]` placeholder has no Reply button, and a
    # crafted event opened a full composer — file input and recorder
    # included — for an anonymous visitor.
    #
    # And only where a reply can be saved: one written under a comment at
    # the depth limit could only be refused ("Reply nesting is too deep").
    #
    # The draft moves with it: text, staged files and the picked GIF are one
    # composer's state, so a Reply click carries all three into the reply
    # box. Clearing only the text lost what was typed while the files and
    # the GIF reappeared under the reply.
    with true <- socket.assigns.can_post? and socket.assigns.composer_position != nil,
         %{status: "published"} = parent <-
           find_comment_in_tree(socket.assigns.comments, comment_uuid),
         true <- reply_fits?(parent, socket.assigns.max_depth) do
      {:noreply,
       socket
       |> assign(:reply_to, comment_uuid)
       |> assign(:composer_open_at, nil)
       |> assign(:editing_uuid, nil)
       |> assign(:editing_content, "")}
    else
      _ -> {:noreply, socket}
    end
  end

  defp handle("cancel_reply", _params, socket) do
    {:noreply, assign(socket, :reply_to, nil)}
  end

  defp handle("edit_comment", %{"id" => comment_uuid}, socket) do
    case PhoenixKitComments.get_comment(comment_uuid) do
      nil ->
        {:noreply, put_notice(socket, :thread, :error, gettext("Comment not found"))}

      # Read fresh, so a comment deleted or hidden since this thread loaded
      # (another tab, a moderator) is not opened for editing. The author's
      # own comment waiting for approval may still be reworded.
      %{status: status} = comment when status != "published" ->
        if own_pending?(comment, socket.assigns[:current_user]),
          do: open_edit(socket, comment),
          else: {:noreply, gone_from_thread(socket, comment_uuid)}

      comment ->
        open_edit(socket, comment)
    end
  end

  defp handle("cancel_edit", _params, socket) do
    {:noreply,
     socket
     |> assign(:editing_uuid, nil)
     |> assign(:editing_content, "")
     |> assign(:editing_decoration_value, "")}
  end

  defp handle({:write, "save_edit"}, params, socket) do
    comment_uuid = socket.assigns.editing_uuid

    # Same Leaf-vs-textarea source split as `add_comment`.
    typed =
      params
      |> Map.get("content")
      |> case do
        nil ->
          if socket.assigns.leaf_editor?,
            do: socket.assigns.editing_content,
            else: ""

        text when is_binary(text) ->
          text

        # `content[x]=y` arrives as a map and used to reach String.trim/1
        # in do_save_edit, killing the host LiveView. The create path was
        # hardened for exactly this payload; the edit path was not.
        _ ->
          ""
      end

    content = write_text(socket, typed)

    # What was typed is what the form shows if the save is refused: LiveView
    # sets a field without the focus (Save has it) back to what the server
    # rendered, and the stored text there lost the whole edit to "too long".
    # Every path that closes the form clears both.
    socket = keep_typed_edit(socket, typed, params)

    # Preload :media so `do_save_edit` can tell a genuinely-empty edit apart
    # from clearing the text of a GIF/attachment comment (which is allowed).
    cond do
      expanded_too_long?(typed, content) ->
        {:noreply, put_notice(socket, :edit, :error, expanded_too_long_message(content))}

      comment = PhoenixKitComments.get_comment(comment_uuid, preload: [:media]) ->
        save_edit_for(socket, comment, content, params)

      true ->
        {:noreply, put_notice(socket, :thread, :error, gettext("Comment not found"))}
    end
  end

  # ── Decoration inline-edit ───────────────────────────────────
  # Decorations live on the consumer's parent resource (e.g. an
  # annotation's title in PhoenixKit's MediaCanvasViewer), not on
  # the comment row. We provide UI + state plumbing; the parent
  # component owns the actual write via the configured per-entry
  # `:on_save` action atom.

  @decoration_label_max 200

  defp handle({:write, "begin_decoration_edit"}, %{"uuid" => comment_uuid}, socket) do
    case decoration_if_permitted(comment_uuid, socket) do
      %{label: label, on_save: on_save, metadata_key: metadata_key} when not is_nil(on_save) ->
        {:noreply,
         socket
         |> assign(:editing_decoration_uuid, {metadata_key, comment_uuid})
         |> assign(:editing_decoration_value, label || "")}

      _ ->
        {:noreply, socket}
    end
  end

  defp handle("cancel_decoration_edit", _params, socket) do
    {:noreply,
     socket
     |> assign(:editing_decoration_uuid, nil)
     |> assign(:editing_decoration_value, "")}
  end

  defp handle(
         {:write, "save_decoration"},
         %{"uuid" => comment_uuid, "label" => label},
         socket
       )
       when is_binary(label) do
    case decoration_if_permitted(comment_uuid, socket) do
      %{on_save: on_save, metadata_key: metadata_key, metadata_value: metadata_value}
      when not is_nil(on_save) ->
        if socket.assigns.parent_module && socket.assigns.parent_id do
          Phoenix.LiveView.send_update(socket.assigns.parent_module,
            id: socket.assigns.parent_id,
            action: on_save,
            metadata_key: metadata_key,
            metadata_value: metadata_value,
            # Capped server-side. `maxlength` on the input is a courtesy to
            # the person typing, not a limit — the event can carry anything.
            label: cap_decoration_label(label),
            actor_uuid: actor_uuid(socket)
          )
        end

      _ ->
        :ok
    end

    {:noreply,
     socket
     |> assign(:editing_decoration_uuid, nil)
     |> assign(:editing_decoration_value, "")}
  end

  # A non-binary `label` (`label[a]=b`) used to reach String.trim/1 and kill
  # the LiveView. Must sit AFTER the real clause, not before it.
  defp handle({:write, "save_decoration"}, _params, socket), do: {:noreply, socket}

  defp handle({:write, "delete_comment"}, %{"id" => comment_uuid}, socket) do
    case PhoenixKitComments.get_comment(comment_uuid) do
      nil ->
        {:noreply, put_notice(socket, :thread, :error, gettext("Comment not found"))}

      comment ->
        do_delete_comment(socket, comment)
    end
  end

  # LAST, after every real clause (including the `{:write, _}` ones). An
  # event with a missing key (`reply_to` with no `id`), a wrong type the
  # clauses above do not take, or a name this component does not know used
  # to raise FunctionClauseError — and a LiveComponent that raises takes the
  # whole host LiveView with it, for a payload anyone can send at the cid.
  defp handle(_event, _params, socket), do: {:noreply, socket}

  defp keep_typed_edit(socket, typed, params) do
    socket = assign(socket, :editing_content, typed)

    case params["label"] do
      label when is_binary(label) -> assign(socket, :editing_decoration_value, label)
      _ -> socket
    end
  end

  defp open_edit(socket, comment) do
    comment_uuid = comment.uuid

    if can_edit_comment?(socket, comment) do
      # When the comment has a matching decoration entry,
      # pre-fill `:editing_decoration_value` so the unified
      # edit form opens with the live label. No-op for comments
      # with no decoration — the input renders behind a guard.
      decoration_label =
        decoration_label_for(comment, socket.assigns.comment_decorations)

      # A title-only edit left open on another comment shares
      # `:editing_decoration_value` with this form, so it is closed: it
      # would otherwise show — and save — this comment's label.
      {:noreply,
       socket
       |> assign(:editing_uuid, comment_uuid)
       |> assign(:editing_content, transform_text(socket, :edit, comment.content))
       |> assign(:editing_decoration_uuid, nil)
       |> assign(:editing_decoration_value, decoration_label)
       |> assign(:reply_to, nil)}
    else
      {:noreply,
       put_notice(
         socket,
         {:comment, comment_uuid},
         :error,
         gettext("You don't have permission to edit this comment")
       )}
    end
  end

  # Forward a decoration label captured by the comment-edit form
  # to the parent component (only when the comment has a matching
  # decoration entry with an `:on_save` action). Called from
  # `save_edit` alongside the comment-content write so a single
  # Save click persists both surfaces in one tick.
  defp maybe_forward_decoration_update(socket, comment, params) do
    label = Map.get(params, "label")
    parent_module = socket.assigns.parent_module
    parent_id = socket.assigns.parent_id

    with true <- is_binary(label),
         true <- parent_module != nil and parent_id != nil,
         %{on_save: on_save, metadata_key: metadata_key, metadata_value: metadata_value}
         when not is_nil(on_save) <-
           find_decoration_for_comment(comment, socket.assigns.comment_decorations) do
      Phoenix.LiveView.send_update(parent_module,
        id: parent_id,
        action: on_save,
        metadata_key: metadata_key,
        metadata_value: metadata_value,
        # Same cap as the dedicated `save_decoration` path. This one forwards
        # a label captured by the comment-edit form, and it trimmed without
        # bounding — so the server-side limit the sibling declares was one
        # forged `save_edit` away from not existing.
        label: cap_decoration_label(label),
        actor_uuid: actor_uuid(socket)
      )
    end

    :ok
  end

  # The host may turn a thread off; the module switch still applies when
  # the host permits it. Read fresh on both updates and write events.
  defp effective_enabled(host_value) when host_value in [nil, true],
    do: PhoenixKitComments.enabled?()

  defp effective_enabled(_host_value), do: false

  # The same question as `:enabled`, asked at event time rather than at
  # render time. `:host_enabled` is the host's own switch, remembered across
  # partial updates; the module setting is always read fresh when the host
  # permits comments.
  defp writes_enabled?(socket) do
    effective_enabled(socket.assigns[:host_enabled]) == true
  end

  defp cap_decoration_label(label) when is_binary(label) do
    label |> String.trim() |> String.slice(0, @decoration_label_max)
  end

  defp actor_uuid(socket) do
    case socket.assigns[:current_user] do
      %{uuid: uuid} -> uuid
      _ -> nil
    end
  end

  # Who is acting, for a write and its activity entry: core's
  # `Actor.opts/1` keys — `actor_uuid` (the account, an organization's in an
  # acting session), `acting_user_uuid` (the person behind it) and
  # `impersonated_by_uuid` (who signed in as them).
  #
  # Read from the host's scope when it passed one FOR THIS ACCOUNT: that is
  # the scope the write is authorised against, and the only place the
  # impersonator is known. A scope for another account says nothing about
  # who is typing here, and a host that passes none leaves the person on
  # `current_user` (core sets `acting_user_uuid` on the session's user).
  defp actor_opts(socket) do
    assigns = socket.assigns

    case {assigns[:current_user], assigns[:host_pk_scope?] && assigns[:pk_scope]} do
      {%{uuid: uuid} = user, %Scope{} = scope} ->
        if Scope.user_uuid(scope) == uuid,
          do: Actor.opts(scope),
          else: Actor.opts(%{phoenix_kit_current_user: user})

      {%{uuid: _uuid} = user, _no_scope} ->
        Actor.opts(%{phoenix_kit_current_user: user})

      _ ->
        []
    end
  end

  # Finds the first decoration entry that matches a comment. Scans
  # `comment_decorations` in iteration order; returns a map with
  # `:label, :on_save, :metadata_key, :metadata_value` or `nil`.
  # Multi-decoration support (rendering more than one label per
  # comment) is intentionally out of scope for now.
  defp find_decoration_for_comment(comment, decorations) when is_map(decorations) do
    metadata = comment.metadata || %{}

    Enum.find_value(decorations, fn {metadata_key, values_map} ->
      with value when is_binary(value) <- Map.get(metadata, metadata_key),
           %{} = entry <- Map.get(values_map, value) do
        entry
        |> Map.put_new(:on_save, nil)
        |> Map.merge(%{metadata_key: metadata_key, metadata_value: value})
      else
        _ -> nil
      end
    end)
  end

  defp find_decoration_for_comment(_, _), do: nil

  # Metadata a CLIENT may set on its own comment.
  #
  # Two things are taken away from it. `"giphy"` is ours. And every key the
  # host registered as a DECORATION is a privilege escalation rather than a
  # preference: `find_decoration_for_comment/2` picks which host record a
  # decoration write renames by looking the comment's metadata up in that
  # map, while `decoration_if_permitted/2` asks only "do you own this
  # COMMENT?" — which you always do, having just posted it. Without this a
  # commenter could point a fresh comment at somebody else's annotation
  # (`metadata[annotation_uuid]=<theirs>`) and rename it through a
  # `send_update` the host cannot tell from a legitimate one. The link
  # between a comment and a host record is the host's to make server-side,
  # never a client's to claim.
  #
  # And only STRINGS come through. A `form_extras` input is always
  # `metadata[<key>]`, one value; `metadata[annotation_uuid][x]=y` arrived as
  # a map, was stored, and then reached an HTML attribute at render, which
  # cannot print a map — every later render of the thread raised, for every
  # reader, until the comment was hidden.
  #
  # And only so MUCH comes through. The length limit covered the text alone:
  # a pushed event could store thousands of keys with long values in the
  # jsonb column, which every reader then loads with the thread and the
  # settings page lists key by key. A `form_extras` slot is a handful of
  # short fields; what is over the limits is dropped, like a non-string.
  @client_metadata_max_keys 50
  @client_metadata_max_key_length 100

  defp client_metadata(params, socket) do
    case Map.get(params, "metadata") do
      # `metadata=foo` rather than `metadata[k]=v` arrives as a binary and
      # used to raise BadMapError before any validation ran.
      %{} = metadata ->
        max_value = PhoenixKitComments.get_max_length()

        metadata
        |> Map.drop(["giphy" | decoration_keys(socket)])
        |> Map.filter(fn {key, value} ->
          is_binary(key) and is_binary(value) and
            String.length(key) <= @client_metadata_max_key_length and
            String.length(value) <= max_value
        end)
        # Sorted first, so which keys survive does not depend on map order.
        |> Enum.sort()
        |> Enum.take(@client_metadata_max_keys)
        |> Map.new()

      _ ->
        %{}
    end
  end

  # The metadata keys a client may never write, because they LINK a comment
  # to a host record.
  #
  # `comment_decorations` alone is not a safe source for this: it is a
  # registry of VALUES, rebuilt from data on every render, so the key is
  # absent whenever the page happens to have nothing to decorate yet — core's
  # `build_comment_decorations/1` returns `%{}` until an annotation is given
  # a title. A comment planted in that window keeps its forged link and
  # decorates the victim's record the moment a title appears. `:decoration_keys`
  # is the static declaration that does not move with the data; hosts using
  # decorations should pass it, and the registry's keys remain a floor.
  defp decoration_keys(socket) do
    declared = socket.assigns[:decoration_keys] || []
    registry = Map.keys(socket.assigns[:comment_decorations] || %{})

    Enum.uniq(declared ++ registry)
  end

  # Label for a comment's matching decoration, or "" when none. Kept
  # separate so the edit_comment handler doesn't nest a case inside its
  # permission `if` (Credo max nesting depth).
  defp decoration_label_for(comment, decorations) do
    case find_decoration_for_comment(comment, decorations) do
      %{label: label} when is_binary(label) -> label
      _ -> ""
    end
  end

  # Same as above but resolves the comment from the in-memory tree
  # by uuid first. Used by the title-only click-to-edit flow which
  # only carries the comment uuid in its phx-value-uuid.
  defp find_decoration_for_comment_uuid(comment_uuid, socket) do
    case find_comment_in_tree(socket.assigns.comments, comment_uuid) do
      nil -> nil
      comment -> find_decoration_for_comment(comment, socket.assigns.comment_decorations)
    end
  end

  # Every id reaching here comes from a client payload, so it can be
  # anything. `to_string/1` below raises Protocol.UndefinedError on a map,
  # which takes the host LiveView down with it — and four handlers
  # (toggle_like, toggle_dislike, reply_to, begin_decoration_edit) hand
  # their id straight to this function. One clause closes all of them.
  defp find_comment_in_tree(_comments, uuid) when not is_binary(uuid), do: nil

  defp find_comment_in_tree([], _uuid), do: nil

  defp find_comment_in_tree([comment | rest], uuid) do
    if to_string(comment.uuid) == to_string(uuid) do
      comment
    else
      find_comment_in_tree(comment.children || [], uuid) ||
        find_comment_in_tree(rest, uuid)
    end
  end

  defp find_comment_in_tree(_, _), do: nil

  defp toggle_reaction(%{assigns: %{current_user: nil}} = socket, comment_uuid, _reaction) do
    {:noreply,
     put_notice(socket, {:comment, comment_uuid}, :error, gettext("Sign in to react to comments"))}
  end

  defp toggle_reaction(socket, comment_uuid, reaction) do
    case find_comment_in_tree(socket.assigns.comments, comment_uuid) do
      nil ->
        {:noreply, put_notice(socket, :thread, :error, gettext("Comment not found"))}

      # A placeholder: deleted, or (kept for its replies) hidden or pending.
      %{status: status} when status != "published" ->
        {:noreply,
         put_notice(
           socket,
           {:comment, comment_uuid},
           :error,
           gettext("Cannot react to a deleted comment")
         )}

      _comment ->
        user_uuid = socket.assigns.current_user.uuid
        result = apply_reaction(comment_uuid, user_uuid, reaction)

        case result do
          {:ok, _} ->
            {:noreply,
             socket
             |> load_comments()
             |> load_reaction_state()}

          {:error, _} ->
            {:noreply,
             put_notice(
               socket,
               {:comment, comment_uuid},
               :error,
               gettext("Failed to update reaction")
             )}
        end
    end
  end

  defp apply_reaction(comment_uuid, user_uuid, :like) do
    if PhoenixKitComments.comment_liked_by?(comment_uuid, user_uuid) do
      PhoenixKitComments.unlike_comment(comment_uuid, user_uuid)
    else
      PhoenixKitComments.like_comment(comment_uuid, user_uuid)
    end
  end

  defp apply_reaction(comment_uuid, user_uuid, :dislike) do
    if PhoenixKitComments.comment_disliked_by?(comment_uuid, user_uuid) do
      PhoenixKitComments.undislike_comment(comment_uuid, user_uuid)
    else
      PhoenixKitComments.dislike_comment(comment_uuid, user_uuid)
    end
  end

  # "Comment added" shows on the new comment, where the eye already is —
  # not at the top of the thread, which a bottom box's writer never sees.
  # A comment waiting for approval shows to its author too (marked), so its
  # word goes there as well; `put_notice/4` falls back to the thread for a
  # comment the tree does not hold.
  defp added_notice_place(%{uuid: uuid}), do: {:comment, uuid}

  # With moderation on, the new comment is `pending`: shown only to its
  # author, marked. "Comment added" over a thread without it read as a lost
  # comment, and people posted it again.
  defp added_message(%{status: "pending"}), do: gettext("Your comment is awaiting approval.")
  defp added_message(_comment), do: gettext("Comment added")

  defp do_create_comment(socket, base_attrs) do
    case consume_attachments(socket) do
      {:error, message} ->
        {:noreply, put_notice(socket, :composer, :error, message)}

      {:ok, file_uuids} ->
        attrs = Map.put(base_attrs, :attachment_file_uuids, file_uuids)

        case PhoenixKitComments.create_comment(
               socket.assigns.resource_type,
               socket.assigns.resource_uuid,
               socket.assigns.current_user.uuid,
               attrs
             ) do
          {:ok, comment} ->
            PhoenixKitComments.sync_comment_mentions(
              comment,
              socket.assigns.current_user.uuid,
              event_scope(socket)
            )

            # The editor is emptied: an always-open composer
            # (`composer_start_open`) is not unmounted by the close below,
            # and Leaf keeps what it shows until told — Max, 2026-11-25:
            # the posted text stayed in the box and Post could be pressed
            # again. A textarea is re-keyed instead (`draft_seq`): LiveView
            # does not overwrite a focused field's value.
            clear_draft_editor(socket)

            send(
              self(),
              {:comments_updated,
               %{
                 resource_type: socket.assigns.resource_type,
                 resource_uuid: socket.assigns.resource_uuid,
                 action: :created
               }}
            )

            {:noreply,
             socket
             |> assign(:new_comment, "")
             |> assign(:post_as_project, nil)
             |> update(:draft_seq, &(&1 + 1))
             |> assign(:reply_to, nil)
             |> assign(:composer_open_at, nil)
             |> assign(:giphy_selected, nil)
             |> assign(:giphy_open?, false)
             |> assign(:giphy_results, [])
             |> assign(:giphy_query, "")
             |> assign(:attach_menu_open?, false)
             |> load_comments()
             |> put_notice(added_notice_place(comment), :info, added_message(comment))}

          {:error, %Ecto.Changeset{} = changeset} ->
            message = changeset_error_message(changeset, gettext("Failed to add comment"))
            {:noreply, put_notice(socket, :composer, :error, message)}

          {:error, reason} when is_atom(reason) ->
            {:noreply, put_notice(socket, :composer, :error, create_error_message(reason))}
        end
    end
  end

  defp create_comment_from(socket, params, comment_text, metadata_params) do
    cond do
      # A file the upload refused (wrong type, too large, over the count)
      # stays in `entries` — never `done?` — until it is removed. Waiting for
      # it to finish meant "Wait for uploads to finish." for ever, with the
      # Post button doing nothing.
      refused_uploads?(socket.assigns.uploads.attachment) ->
        {:noreply,
         put_notice(
           socket,
           :composer,
           :error,
           gettext("Remove the files that can't be attached, then post again.")
         )}

      not reply_target_live?(socket) ->
        {:noreply,
         socket
         |> assign(:reply_to, nil)
         |> load_comments()
         |> load_reaction_state()
         |> put_notice(
           :thread,
           :error,
           gettext("The comment you were replying to is no longer available.")
         )}

      true ->
        precheck_and_create(socket, params, comment_text, metadata_params)
    end
  end

  defp refused_uploads?(upload) do
    upload_errors(upload) != [] or Enum.any?(upload.entries, &(not &1.valid?))
  end

  # The reply box was opened on a comment that was live THEN. Asked again at
  # submit, from the database: a parent hidden or deleted meanwhile took the
  # reply anyway — stored, published, invisible under a parent nobody sees,
  # and confirmed with "Comment added".
  defp reply_target_live?(%{assigns: %{reply_to: nil}}), do: true

  defp reply_target_live?(%{assigns: %{reply_to: parent_uuid} = assigns}) do
    case PhoenixKitComments.get_comment(parent_uuid) do
      %{status: "published"} = parent -> on_this_resource?(parent, assigns)
      _ -> false
    end
  end

  # Whether a comment belongs to the record this thread shows — the IDOR
  # check of every write that takes a comment uuid. The uuid is compared
  # without regard to case: the database answers lower case, and a host may
  # well pass the record's uuid as it got it.
  defp on_this_resource?(comment, assigns) do
    comment.resource_type == assigns.resource_type and
      String.downcase(to_string(comment.resource_uuid)) ==
        String.downcase(to_string(assigns.resource_uuid))
  end

  defp precheck_and_create(socket, params, comment_text, metadata_params) do
    metadata =
      case socket.assigns.giphy_selected do
        nil -> metadata_params
        gif -> Map.put(metadata_params, "giphy", gif)
      end

    actor = actor_opts(socket)

    base_attrs = %{
      content: comment_text,
      parent_uuid: socket.assigns.reply_to,
      metadata: metadata,
      attribution: resolve_attribution(socket, params),
      # The person writing for an organization's account, and who signed in
      # as them: server-read, like the attribution (`actor_opts/1`).
      acting_user: actor[:acting_user_uuid],
      impersonated_by_uuid: actor[:impersonated_by_uuid]
    }

    entries = socket.assigns.uploads.attachment.entries
    entry_count = length(entries)

    # Precheck before `consume_uploaded_entries` so depth / length /
    # cap / feature-flag failures don't burn the upload — the entries
    # stay staged and the user can fix the input and resubmit.
    # `do_create_comment/2` carries the local Leaf-draft reset and the
    # composer / attach-menu close assigns on success.
    case PhoenixKitComments.precheck_create(
           socket.assigns.resource_type,
           socket.assigns.resource_uuid,
           socket.assigns.current_user.uuid,
           base_attrs,
           entry_count
         ) do
      :ok ->
        # `consume_uploaded_entries/3` raises "cannot consume uploaded files
        # when entries are still in progress", and a LiveComponent raising
        # takes the whole host LiveView with it — composer draft, staged
        # files and any sibling state. The submit button has no disabled
        # state while a file is climbing, so this was one impatient click on
        # a slow connection.
        if uploads_done?(entries) do
          do_create_comment(socket, base_attrs)
        else
          {:noreply,
           put_notice(socket, :composer, :uploading, gettext("Wait for uploads to finish."))}
        end

      {:error, reason} ->
        {:noreply, put_notice(socket, :composer, :error, create_error_message(reason))}
    end
  end

  # The one way this component tells the person something. `place` is where
  # they are looking: `:composer` (the open new-comment or reply form),
  # `:edit` (the edit form), `{:comment, uuid}` (under that comment) or
  # `:thread` (the top of the thread). A comment no longer in the tree falls
  # back to the thread. `kind` is `:error`, `:info`, or `:uploading` (shown
  # only while an upload is still running, so it goes away by itself).
  defp put_notice(socket, {:comment, uuid} = place, kind, message) do
    place =
      if find_comment_in_tree(socket.assigns[:comments] || [], uuid), do: place, else: :thread

    set_notice(socket, place, kind, message)
  end

  defp put_notice(socket, place, kind, message), do: set_notice(socket, place, kind, message)

  # Every notice is a new one, numbered: the toast's id carries the number,
  # so a second "Comment added" is a new element whose fade plays again
  # (an unchanged element kept its finished, hidden animation).
  defp set_notice(socket, place, kind, message) do
    socket
    |> assign(:notice_seq, (socket.assigns[:notice_seq] || 0) + 1)
    |> assign(:notice, {place, kind, message})
  end

  defp paste_refused_message("editing"),
    do: gettext("Files can't be added while editing a comment. Add them to a new comment.")

  defp paste_refused_message("attach_failed"),
    do: gettext("The pasted file could not be attached. Try the attach button.")

  defp paste_refused_message(_attachments_off),
    do: gettext("Files can't be attached to comments here.")

  # An image written into the text as a data URL — what the editor did with
  # a pasted screenshot before the paste became an attachment (a browser
  # with the old script cached can still send one). Refused in so many
  # words instead of as "exceeds maximum length".
  @inline_image ~r/data:image\/[a-z0-9.+-]+;base64,/i

  defp inline_image?(text) when is_binary(text), do: Regex.match?(@inline_image, text)
  defp inline_image?(_text), do: false

  defp inline_image_message,
    do: gettext("Images can't be pasted into the text. Paste the image again to attach it.")

  defp create_error_message(:empty_comment), do: gettext("Comment can't be empty")
  defp create_error_message(:attachments_disabled), do: gettext("Attachments are disabled")

  defp create_error_message(:too_many_attachments) do
    max = PhoenixKitComments.get_max_attachments()

    ngettext(
      "Up to %{count} attachment per comment",
      "Up to %{count} attachments per comment",
      max,
      count: max
    )
  end

  defp create_error_message(:max_depth_exceeded), do: gettext("Reply nesting is too deep")

  defp create_error_message(:content_too_long),
    do: too_long_message(PhoenixKitComments.get_max_length())

  defp create_error_message(:invalid_user_uuid), do: gettext("Invalid user")
  # The person behind an acting session no longer exists.
  defp create_error_message(:invalid_acting_user), do: gettext("Invalid user")
  defp create_error_message(:invalid_file_uuid), do: gettext("Invalid file attachment")

  # A parent that is malformed, gone, or a comment on another resource.
  defp create_error_message(:invalid_parent), do: gettext("Invalid comment for this resource")

  # Non-string content, or a NUL byte (U+0000), which Postgres cannot store.
  defp create_error_message(:invalid_content), do: null_byte_message()
  defp create_error_message(_), do: gettext("Failed to add comment")

  defp null_byte_message,
    do: gettext("The text contains a character that can't be saved. Remove it and try again.")

  # The same words for a new comment and an edit, with the limit in them.
  defp too_long_message(max_length),
    do:
      ngettext(
        "Comment exceeds maximum length of %{count} character",
        "Comment exceeds maximum length of %{count} characters",
        max_length,
        count: max_length
      )

  defp do_delete_comment(socket, comment) do
    cond do
      # First verify the comment belongs to the current resource (IDOR protection)
      not on_this_resource?(comment, socket.assigns) ->
        {:noreply,
         put_notice(socket, :thread, :error, gettext("Invalid comment for this resource"))}

      not can_delete_comment?(socket, comment) ->
        {:noreply,
         put_notice(
           socket,
           {:comment, comment.uuid},
           :error,
           gettext("You don't have permission to delete this comment")
         )}

      # Read fresh at the click. A second tab, or a moderator, may have
      # deleted it since this thread loaded; deleting again wrote a second
      # audit row and fired the host's `on_comment_deleted` twice.
      comment.status == "deleted" ->
        {:noreply, already_deleted(socket, comment.uuid)}

      true ->
        execute_delete(socket, comment)
    end
  end

  defp already_deleted(socket, comment_uuid) do
    socket
    |> load_comments()
    |> load_reaction_state()
    |> put_notice(
      {:comment, comment_uuid},
      :info,
      gettext("This comment had already been deleted.")
    )
  end

  defp do_save_edit(socket, comment, content, params) do
    max_length = PhoenixKitComments.get_max_length()
    content = String.trim(content)

    cond do
      # An image written into the text as a data URL (a browser with the
      # pre-paste-hook script cached). The same refusal a new comment gets,
      # in the words for an edit, which cannot take attachments.
      inline_image?(content) ->
        {:noreply, put_notice(socket, :edit, :error, paste_refused_message("editing"))}

      # Empty text is only rejected when there's nothing else to the comment.
      # A GIF- or attachment-only comment is valid (the changeset agrees), so
      # clearing its text must be allowed.
      content == "" and is_nil(comment_gif(comment)) and comment_media(comment) == [] ->
        {:noreply, put_notice(socket, :edit, :error, gettext("Comment can't be empty"))}

      String.length(content) > max_length ->
        {:noreply, put_notice(socket, :edit, :error, too_long_message(max_length))}

      not can_edit_comment?(socket, comment) ->
        {:noreply,
         put_notice(
           socket,
           :edit,
           :error,
           gettext("You don't have permission to edit this comment")
         )}

      true ->
        do_update_comment(socket, comment, content, params)
    end
  end

  defp do_update_comment(socket, comment, content, params) do
    # Who edited it. `update_comment/3` forwards the actor keys to the
    # activity log, and without one the trail reads "a comment was edited"
    # with nobody attached — which is every edit made from an embedded
    # thread, i.e. the path ordinary users take. The admin page has always
    # threaded it; this one did not.
    #
    # `actor_opts/1` also names the person behind an organization's session:
    # the one editing now. The comment keeps the person who wrote it.
    opts = actor_opts(socket)
    {attrs, opts, requeued?} = moderated_edit(socket, comment, content, opts)

    case PhoenixKitComments.update_comment(comment, attrs, opts) do
      {:ok, updated} ->
        # The decoration label the edit form carried (a comment whose
        # decoration has an `on_save`) goes to the host only once the body
        # edit has gone through: forwarded first, a refused edit ("can't be
        # empty", "too long") still renamed the host's record — half an edit.
        maybe_forward_decoration_update(socket, comment, params)

        # An edit that ADDS a mention pings; one that only reshuffles text
        # already mentioning someone pings nobody, because sync/4 returns
        # what is new and delivery is claimed once.
        PhoenixKitComments.sync_comment_mentions(
          updated,
          socket.assigns.current_user.uuid,
          event_scope(socket)
        )

        # Same host contract as create/delete: a host showing this
        # resource's latest comments inline must see the new text without
        # a reload.
        send(
          self(),
          {:comments_updated,
           %{
             resource_type: socket.assigns.resource_type,
             resource_uuid: socket.assigns.resource_uuid,
             action: :updated
           }}
        )

        {:noreply,
         socket
         |> assign(:editing_uuid, nil)
         |> assign(:editing_content, "")
         |> load_comments()
         |> edit_saved_notice(comment.uuid, requeued?)}

      # A moderator acted between the read and the write.
      {:error, :status_changed} ->
        save_after_status_change(socket, comment, content, params)

      {:error, :not_found} ->
        {:noreply,
         socket
         |> assign(:editing_uuid, nil)
         |> assign(:editing_content, "")
         |> load_comments()
         |> load_reaction_state()
         |> put_notice(:thread, :error, gettext("Comment not found"))}

      {:error, %Ecto.Changeset{} = changeset} ->
        message = changeset_error_message(changeset, gettext("Failed to update comment"))
        {:noreply, put_notice(socket, :edit, :error, message)}
    end
  end

  # A pending comment approved while its author was rewording it is an
  # ordinary published comment now, so the edit is saved as an edit of one
  # (back to pending under Require Moderation) instead of being thrown away
  # with "no longer available" on a comment everyone can see. Once only: the
  # retry starts from "published", and a refusal there means it was hidden,
  # deleted or sent back, which closes the form.
  defp save_after_status_change(socket, %{status: "pending"} = comment, content, params) do
    case PhoenixKitComments.get_comment(comment.uuid, preload: [:media]) do
      %{status: "published"} = approved -> save_edit_for(socket, approved, content, params)
      _ -> {:noreply, gone_from_thread(socket, comment.uuid)}
    end
  end

  defp save_after_status_change(socket, comment, _content, _params),
    do: {:noreply, gone_from_thread(socket, comment.uuid)}

  # Require Moderation covers edits too: an author's (or anyone's who does
  # not moderate the record) changed text goes back to pending, like a new
  # comment, instead of going public at once with its new mention pings. The
  # moderator is asked afresh (`event_scope/1`), not the render-time assign.
  #
  # Every edit requires, under the row lock, the status it was decided on: one
  # racing a hide or delete neither brings the comment back nor rewrites it
  # under "Comment updated", and one racing an approval is decided again
  # (`save_after_status_change/4`).
  defp moderated_edit(_socket, %{status: "pending"}, content, opts),
    do: {%{content: content}, Keyword.put(opts, :require_status, "pending"), true}

  defp moderated_edit(socket, comment, content, opts) do
    requeue? =
      PhoenixKitComments.moderation_enabled?() and
        content != String.trim(comment.content || "") and
        not viewer_moderates?(event_scope(socket), comment.resource_type, comment.resource_uuid)

    attrs = if requeue?, do: %{content: content, status: "pending"}, else: %{content: content}

    {attrs, Keyword.put(opts, :require_status, "published"), requeue?}
  end

  defp edit_saved_notice(socket, comment_uuid, true),
    do:
      put_notice(
        socket,
        {:comment, comment_uuid},
        :info,
        gettext(
          "Your edit is waiting for approval. Until a moderator approves it, the comment is not shown to others."
        )
      )

  defp edit_saved_notice(socket, comment_uuid, false),
    do: put_notice(socket, {:comment, comment_uuid}, :info, gettext("Comment updated"))

  defp execute_delete(socket, comment) do
    # Same reason as `do_update_comment/4`: the deletion is logged either
    # way, but an audit row without an actor cannot answer the one question
    # asked of it.
    case PhoenixKitComments.delete_comment(comment, actor_opts(socket)) do
      {:ok, _} ->
        send(
          self(),
          {:comments_updated,
           %{
             resource_type: socket.assigns.resource_type,
             resource_uuid: socket.assigns.resource_uuid,
             action: :deleted
           }}
        )

        {:noreply,
         socket
         |> load_comments()
         |> put_notice({:comment, comment.uuid}, :info, gettext("Comment deleted"))}

      # Deleted (or removed) between the read above and the locked write.
      {:error, :already_deleted} ->
        {:noreply, already_deleted(socket, comment.uuid)}

      {:error, :not_found} ->
        {:noreply,
         socket
         |> load_comments()
         |> load_reaction_state()
         |> put_notice(:thread, :error, gettext("Comment not found"))}

      {:error, _} ->
        {:noreply,
         put_notice(socket, {:comment, comment.uuid}, :error, gettext("Failed to delete comment"))}
    end
  end

  defp consume_attachments(%{assigns: %{uploads: %{attachment: %{entries: []}}}}),
    do: {:ok, []}

  defp consume_attachments(socket) do
    user_uuid = socket.assigns.current_user.uuid

    # Asked once per comment, not once per file: the hook is host code that
    # may resolve (or build) a whole folder chain.
    folder_uuid =
      PhoenixKitComments.Attachments.parent_folder_uuid(
        socket.assigns.resource_type,
        socket.assigns.resource_uuid,
        user_uuid
      )

    socket
    |> consume_uploaded_entries(:attachment, &store_entry(&1, &2, user_uuid, folder_uuid))
    |> partition_upload_results()
  end

  # The results reach an open reply box through the thread ctx too.
  @impl true
  def handle_async(:giphy_search, result, socket),
    do: {:noreply, socket |> giphy_result(result) |> put_thread_ctx()}

  defp giphy_result(socket, {:ok, {:ok, results}}) do
    socket
    |> assign(:giphy_searching?, false)
    |> assign(:giphy_results, results)
  end

  defp giphy_result(socket, {:ok, {:error, reason}}) do
    socket
    |> assign(:giphy_searching?, false)
    |> assign(:giphy_results, [])
    |> put_notice(:composer, :error, giphy_error_message(reason))
  end

  defp giphy_result(socket, {:exit, _reason}) do
    socket
    |> assign(:giphy_searching?, false)
    |> assign(:giphy_results, [])
    |> put_notice(:composer, :error, gettext("Giphy search failed. Please try again."))
  end

  defp giphy_error_message(:giphy_disabled), do: gettext("GIFs are turned off here.")

  defp giphy_error_message(:missing_api_key),
    do: gettext("Giphy search failed. Check the API key in settings.")

  defp giphy_error_message(_other), do: gettext("Giphy search failed. Please try again.")

  # A browser-supplied filename reaches storage and, from there, download
  # headers. Path separators and control characters come out; the rest is
  # left recognisable to whoever uploaded it.
  defp safe_filename(name) when is_binary(name) do
    name
    |> Path.basename()
    |> String.replace(~r/[\x00-\x1f\/\\]/, "")
    |> String.slice(0, 200)
    |> case do
      "" -> "attachment"
      cleaned -> cleaned
    end
  end

  defp safe_filename(_name), do: "attachment"

  defp save_edit_for(socket, comment, content, params) do
    cond do
      not on_this_resource?(comment, socket.assigns) ->
        {:noreply,
         put_notice(socket, :thread, :error, gettext("Invalid comment for this resource"))}

      # `comment` is read fresh at submit. An edit form left open while the
      # comment was deleted or hidden elsewhere saved into it anyway: new text
      # on a deleted row, "Comment updated", and @-pings for a comment
      # nobody can read.
      comment.status != "published" and not own_pending?(comment, socket.assigns[:current_user]) ->
        {:noreply, gone_from_thread(socket, comment.uuid)}

      not can_edit_comment?(socket, comment) ->
        {:noreply, put_notice(socket, :edit, :error, gettext("You cannot edit this comment"))}

      true ->
        do_save_edit(socket, comment, content, params)
    end
  end

  # A comment this thread still showed has been deleted or hidden elsewhere.
  # The thread is reloaded so the reader sees where things stand.
  defp gone_from_thread(socket, comment_uuid) do
    socket
    |> assign(editing_uuid: nil, editing_content: "", editing_decoration_value: "")
    |> load_comments()
    |> load_reaction_state()
    |> put_notice(
      {:comment, comment_uuid},
      :error,
      gettext("This comment is no longer available.")
    )
  end

  defp mentions_available?, do: PhoenixKit.Mentions.enabled?()

  # How the plain textarea offers mentions: `:page` (the LiveView answers the
  # search, as ever), `:component` (this one does, for a thread that limits
  # what is offered: the page knows nothing of the limit) or `nil`.
  defp assign_textarea_mentions(%{assigns: assigns} = socket) do
    limited? =
      assigns.mention_records == false or
        PhoenixKitComments.mention_rule?(assigns[:resource_type])

    mode =
      cond do
        !assigns.mentions_on -> nil
        not limited? -> :page
        core_answers?() -> :component
        true -> nil
      end

    assign(socket, :textarea_mentions, mode)
  end

  # Absent from core 3.14.1, this package's floor.
  defp core_answers? do
    Code.ensure_loaded?(PhoenixKit.Mentions.Live) and
      function_exported?(PhoenixKit.Mentions.Live, :answer, 2)
  end

  @doc false
  # The reply to the plain textarea's search. The rule is asked for every
  # search, so someone taken off a thread stops being offered at once.
  @spec mention_answer(map(), map()) :: map()
  def mention_answer(%{current_user: %{uuid: user_uuid}, mentions_on: true} = assigns, params) do
    if core_answers?() do
      scope = assigns_event_scope(assigns)

      opts = [
        scope: scope,
        user_uuid: user_uuid,
        kinds: if(assigns[:mention_records] == false, do: [:user], else: [:user, :resource])
      ]

      opts = people_opts(others_in_thread(assigns, scope)) ++ opts

      # A plain call would be a compile warning on a core without it.
      # credo:disable-for-next-line Credo.Check.Refactor.Apply
      apply(PhoenixKit.Mentions.Live, :answer, [params, opts])
    else
      no_mentions(params)
    end
  rescue
    _ -> no_mentions(params)
  catch
    :exit, _ -> no_mentions(params)
  end

  def mention_answer(_assigns, params), do: no_mentions(params)

  defp no_mentions(params), do: %{results: [], seq: params["seq"]}

  defp thread_people(assigns, scope),
    do: PhoenixKitComments.mentionable(assigns[:resource_type], assigns[:resource_uuid], scope)

  # Whom the writer can mention: the thread's list without themselves, both the
  # account they write as and the person acting for it.
  defp others_in_thread(assigns, scope) do
    case thread_people(assigns, scope) do
      :all -> :all
      people -> people -- [assigns.current_user.uuid, Scope.acting_user_uuid(scope)]
    end
  end

  # `people:` offers them whatever their roles. `only:` keeps a core that does
  # not know it from offering anyone else.
  defp people_opts(:all), do: []
  defp people_opts(people), do: [people: people, only: people]

  defp in_thread?(:all, _uuid), do: true
  defp in_thread?(people, uuid), do: String.downcase(to_string(uuid)) in people

  defp mention_hint(%{mention_records: false}), do: gettext("Type @ to mention someone.")
  defp mention_hint(_ctx), do: gettext("Type @ to mention someone, # to link a record.")

  # A draft, and the host's warnings for the people it mentions
  # (`mention_warning`), once each, in the order they appear. The host is
  # asked again only when the set of people changes — not on every
  # keystroke — and never lets a raise or exit through. Stored with the
  # draft it was worked out for (`mention_warnings/1`).
  defp put_draft(socket, text) do
    socket
    |> assign(:new_comment, text)
    |> assign_mention_warnings(text)
  end

  defp assign_mention_warnings(socket, text) do
    case socket.assigns[:mention_warning] do
      check when is_function(check, 1) ->
        uuids =
          text
          |> Token.parse()
          |> Enum.filter(&(&1.kind == :user))
          |> Enum.map(& &1.uuid)
          |> Enum.uniq()

        list =
          case socket.assigns[:mention_warnings] do
            %{uuids: ^uuids, list: list} -> list
            _ -> Enum.flat_map(uuids, &warning_for(check, &1))
          end

        assign(socket, :mention_warnings, %{for: text, uuids: uuids, list: list})

      _ ->
        assign(socket, :mention_warnings, nil)
    end
  end

  defp warning_for(check, uuid) do
    case safe_warning(check, uuid) do
      message when is_binary(message) and message != "" -> [message]
      _ -> []
    end
  end

  # The warnings for the draft on screen; none once it is posted, cancelled
  # or replaced (the stored ones were for another text).
  defp mention_warnings(%{mention_warnings: %{for: text, list: list}, new_comment: text}),
    do: list

  defp mention_warnings(_ctx), do: []

  defp safe_warning(check, uuid) do
    check.(uuid)
  rescue
    _ -> nil
  catch
    :exit, _ -> nil
  end

  defp uploads_done?(entries), do: Enum.all?(entries, & &1.done?)

  defp store_entry(meta, entry, user_uuid, folder_uuid) do
    # Measure the bytes we actually received. Storage reconciles the MIME
    # claim with its image sniffer before persisting the file.
    stat_size =
      case File.stat(meta.path) do
        {:ok, %{size: size}} -> size
        _ -> entry.client_size
      end

    opts = [
      filename: safe_filename(entry.client_name),
      content_type:
        PhoenixKitComments.Attachments.content_type(entry.client_type, entry.client_name),
      size_bytes: stat_size,
      user_uuid: user_uuid
    ]

    case Storage.store_file(meta.path, opts) do
      {:ok, %Storage.File{} = file} ->
        PhoenixKitComments.Attachments.place_file(file, folder_uuid)

        {:ok, {:ok, file.uuid}}

      {:error, reason} ->
        {:ok, {:error, reason}}
    end
  end

  defp partition_upload_results(results) do
    case Enum.split_with(results, &match?({:ok, _}, &1)) do
      {oks, []} ->
        {:ok, Enum.map(oks, fn {:ok, uuid} -> uuid end)}

      {_, [{:error, reason} | _]} ->
        # Logged, not shown. `reason` comes back from storage as raw strings,
        # provider errors and changesets — bucket names and internal paths
        # in a banner the uploader reads.
        Logger.warning("[PhoenixKitComments] attachment upload failed: #{inspect(reason)}")
        {:error, gettext("Upload failed. Please try again.")}
    end
  end

  # One query: the tree. A published-comment COUNT ran next to it on every
  # load — every post, edit, delete and reaction toggle — and nothing
  # rendered it.
  defp load_comments(socket) do
    comments =
      PhoenixKitComments.get_comment_tree(
        socket.assigns.resource_type,
        socket.assigns.resource_uuid,
        viewer_uuid: current_user_uuid(socket)
      )

    socket
    |> assign(:comments, display_order(comments, socket.assigns))
    |> render_bodies()
  end

  # Every body as THIS reader sees it — mentions resolved against their
  # scope, then markdown — once per load, keyed by comment uuid. Rendering in
  # the template ran MDEx and the mention lookups for every comment on every
  # re-render of the list. `Markdown.render_markdown/1` is the sanitiser, so
  # what is stored here is already safe to print.
  defp render_bodies(socket) do
    comments = comments_with_text(socket.assigns.comments)
    allowed = readable_people(comments, socket.assigns)
    people = mentioned_people(comments, socket.assigns, allowed)

    bodies =
      Map.new(comments, fn comment ->
        {comment.uuid, render_body(comment.content, socket.assigns, people, allowed)}
      end)

    assign(socket, :rendered_bodies, bodies)
  end

  # Whose current name a mention may show this reader: the thread's own rule,
  # asked only when a comment mentions someone.
  defp readable_people(comments, assigns) do
    if Enum.any?(comments, &String.contains?(&1.content, "[user:")),
      do: thread_people(assigns, assigns[:pk_scope]),
      else: :all
  end

  defp current_user_uuid(socket) do
    case socket.assigns[:current_user] do
      %{uuid: uuid} -> uuid
      _ -> nil
    end
  end

  # The author's own comment waiting for approval (new, or edited under
  # Require Moderation): `get_comment_tree/3` hands it over whole for them,
  # and it is shown as theirs, marked, with no reply or reaction.
  defp own_pending?(%{status: "pending", user_uuid: user_uuid}, %{uuid: uuid}),
    do: user_uuid == uuid

  defp own_pending?(_comment, _user), do: false

  # Render a readable person mention with their avatar and display name.
  # The chip is built after markdown rendering because the sanitiser
  # strips classes, and nothing a writer typed may reach the page unescaped.
  # Each such mention becomes a placeholder no one can type (a per-render
  # nonce), the rest goes through markdown and the sanitiser as before, and
  # the placeholders are swapped for the chips in the sanitised HTML.
  defp render_body(content, assigns, people, allowed) do
    {content, outsiders} = plain_outsiders(content, allowed)
    {content, chips} = chip_mentions(content, assigns, people)
    chips = Map.merge(chips, outsiders)

    content
    |> resolve_mentions(assigns)
    |> Markdown.render_markdown()
    |> put_chips(chips)
  end

  # The sanitiser serialises quoted attributes canonically. A placeholder in
  # a URL needs percent encoding, one in another attribute or in a link or
  # code block needs escaped text, and one in ordinary text can become HTML.
  @html_tag ~r{<(/?)([a-zA-Z][a-zA-Z0-9]*)(?:[^>"]|"[^"]*")*>}
  @chip_holders ~w(a code pre)

  defp put_chips(html, chips) when chips == %{}, do: html

  defp put_chips(html, chips) do
    @html_tag
    |> Regex.split(html, include_captures: true)
    |> Enum.map_reduce(0, fn piece, inside ->
      case Regex.run(@html_tag, piece) do
        [^piece, slash, name] ->
          {swap_attributes(piece, chips), inside + holder_step(slash, name, piece)}

        _ ->
          {swap_placeholders(piece, chips, if(inside > 0, do: :plain, else: :chip)), inside}
      end
    end)
    |> elem(0)
    |> IO.iodata_to_binary()
  end

  defp holder_step(slash, name, tag) do
    cond do
      String.downcase(name) not in @chip_holders -> 0
      slash == "/" -> -1
      String.ends_with?(tag, "/>") -> 0
      true -> 1
    end
  end

  defp swap_attributes(tag, chips) do
    Regex.replace(~r/([\w:-]+)="([^"]*)"/, tag, fn _, attr, value ->
      form = if attr in ["src", "href", "cite"], do: :url, else: :plain
      attr <> "=\"" <> swap_placeholders(value, chips, form) <> "\""
    end)
  end

  defp swap_placeholders(piece, chips, form) do
    Regex.replace(~r/PKCHIP[A-Z2-7]{10}X[0-9]+X/, piece, fn placeholder ->
      case chips do
        %{^placeholder => versions} -> Map.fetch!(versions, form)
        _ -> placeholder
      end
    end)
  end

  # A person the thread does not let this reader see mentioned: the words the
  # writer typed and nothing looked up. Core would show the account's current
  # name, which is how a token typed by hand could be used to learn it. By the
  # token's TYPE, whatever its trigger: `#[user:…]` names a person as well.
  # Swapped in after the sanitiser, like the chips, so the words stay text.
  defp plain_outsiders(content, :all), do: {content, %{}}

  defp plain_outsiders(content, allowed) do
    nonce = chip_nonce(content)

    {by_raw, names} =
      content
      |> Token.parse()
      |> Enum.filter(&(&1.type == "user" and not in_thread?(allowed, &1.uuid)))
      |> Enum.uniq_by(& &1.raw)
      |> Enum.with_index()
      |> Enum.reduce({%{}, %{}}, fn {token, index}, {by_raw, names} ->
        placeholder = "PKCHIP#{nonce}X#{index}X"
        name = "@" <> token.label

        {Map.put(by_raw, token.raw, placeholder),
         Map.put(names, placeholder, Map.put(plain_versions(name), :chip, escape(name)))}
      end)

    {swap_tokens(content, by_raw), names}
  end

  defp plain_versions(name),
    do: %{plain: escape(name), url: URI.encode(name, &URI.char_unreserved?/1)}

  defp escape(name), do: name |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

  # Token.split/1 removes a literal mention's escape. Preserve the original
  # spelling until core processes the remaining tokens in resolve_mentions/2.
  defp swap_tokens(content, by_raw),
    do: Regex.replace(Token.pattern(), content, fn raw -> Map.get(by_raw, raw, raw) end)

  # The accounts every readable @ mention on the page names, in one read.
  # None on a public surface (`withhold_mention_titles`): there a person is
  # a name only, never their uuid or avatar.
  defp mentioned_people(comments, assigns, allowed) do
    uuids =
      if assigns[:withhold_mention_titles] == true do
        []
      else
        comments
        |> Enum.flat_map(&Token.parse(&1.content || ""))
        |> Enum.flat_map(fn
          %Token{kind: :user, type: "user", uuid: uuid} when is_binary(uuid) -> [uuid]
          _ -> []
        end)
        |> Enum.uniq()
        |> Enum.filter(&in_thread?(allowed, &1))
      end

    case uuids do
      [] -> %{}
      _ -> uuids |> Auth.get_users_by_uuids() |> Map.new(&{&1.uuid, &1})
    end
  rescue
    _ -> %{}
  catch
    :exit, _ -> %{}
  end

  defp chip_mentions(content, _assigns, people) when people == %{}, do: {content, %{}}

  defp chip_mentions(content, assigns, people) when is_binary(content) do
    tokens =
      content
      |> Token.parse()
      |> Enum.filter(&(&1.kind == :user and &1.type == "user" and is_map_key(people, &1.uuid)))
      |> Enum.uniq_by(& &1.raw)

    case tokens do
      [] -> {content, %{}}
      _ -> chip_readable_mentions(content, assigns, people, tokens)
    end
  rescue
    _ -> {content, %{}}
  end

  defp chip_mentions(content, _assigns, _people), do: {content, %{}}

  # One placeholder per distinct token, so the same mention written twice
  # (a reference link's label and its definition) stays the same text.
  defp chip_readable_mentions(content, assigns, people, tokens) do
    context =
      PhoenixKit.Mentions.context(Enum.map_join(tokens, " ", & &1.raw),
        scope: assigns[:pk_scope],
        user_uuid: assigns[:current_user] && assigns.current_user.uuid,
        withhold_titles: false
      )

    nonce = chip_nonce(content)

    {by_raw, chips} =
      Enum.reduce(tokens, {%{}, %{}}, fn token, {by_raw, chips} = acc ->
        case Map.get(context, {token.type, token.uuid}) do
          %{state: :ok} = info ->
            placeholder = "PKCHIP#{nonce}X#{map_size(by_raw)}X"
            name = "@" <> to_string(info[:title] || "")

            versions =
              Map.put(
                plain_versions(name),
                :chip,
                mention_chip_html(token.uuid, info, people[token.uuid], assigns[:pk_scope])
              )

            {Map.put(by_raw, token.raw, placeholder), Map.put(chips, placeholder, versions)}

          _ ->
            acc
        end
      end)

    {swap_tokens(content, by_raw), chips}
  end

  # Letters and digits only, so markdown leaves it alone; never one the
  # text already holds.
  defp chip_nonce(content) do
    nonce = :crypto.strong_rand_bytes(6) |> Base.encode32(padding: false)
    if String.contains?(content, nonce), do: chip_nonce(content), else: nonce
  end

  # Core's one person chip (`UserInfo.person_chip/1`), so a tag in a
  # comment, a tag in a description and a task's assignee look the same and
  # the name sits on the text's baseline (Max, 2026-11-25).
  #
  # The viewer's scope goes with it: core shows an email-derived picture
  # (Gravatar) only to a viewer whose scope may see people's emails, and
  # without one every chip fell back to initials for every viewer.
  defp mention_chip_html(uuid, info, person, scope) do
    %{
      __changed__: nil,
      scope: scope,
      person: person,
      name: info[:title] || "",
      uuid: uuid,
      href: info[:path] && Routes.path(info[:path]),
      class: nil,
      rest: %{}
    }
    |> UserInfo.person_chip()
    |> Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  # A `[removed]` placeholder keeps its text in the row; it is never shown.
  # Someone else's pending comment arrives blanked; only the reader's own
  # comes with its text.
  defp comments_with_text(comments) do
    Enum.flat_map(comments, fn comment ->
      own =
        if comment.status in ["published", "pending"] and is_binary(comment.content) and
             comment.content != "",
           do: [comment],
           else: []

      own ++ comments_with_text(comment.children || [])
    end)
  end

  # The roots as the box's place says (see `:order`); the tree comes
  # oldest first, and replies keep that order.
  defp display_order(comments, assigns) do
    case effective_order(assigns) do
      :newest_first -> Enum.reverse(comments)
      :oldest_first -> comments
    end
  end

  @doc false
  @spec effective_order(map()) :: :newest_first | :oldest_first
  def effective_order(%{order: order}) when order in [:newest_first, :oldest_first], do: order
  def effective_order(%{composer_position: :bottom}), do: :oldest_first
  def effective_order(_assigns), do: :newest_first

  # A chat (the box at the bottom, the oldest first) opens at its newest
  # comment and follows new ones while the reader is at the bottom.
  @doc false
  @spec chat?(map()) :: boolean()
  def chat?(assigns),
    do: assigns[:composer_position] == :bottom and effective_order(assigns) == :oldest_first

  defp load_reaction_state(%{assigns: %{show_likes: false}} = socket) do
    socket
    |> assign(:liked_comment_uuids, MapSet.new())
    |> assign(:disliked_comment_uuids, MapSet.new())
  end

  defp load_reaction_state(%{assigns: %{current_user: nil}} = socket) do
    socket
    |> assign(:liked_comment_uuids, MapSet.new())
    |> assign(:disliked_comment_uuids, MapSet.new())
  end

  defp load_reaction_state(socket) do
    comment_uuids = comment_tree_uuids(socket.assigns.comments)
    user_uuid = socket.assigns.current_user.uuid

    socket
    |> assign(
      :liked_comment_uuids,
      PhoenixKitComments.list_user_liked_comment_uuids(user_uuid, comment_uuids)
      |> MapSet.new()
    )
    |> assign(
      :disliked_comment_uuids,
      PhoenixKitComments.list_user_disliked_comment_uuids(user_uuid, comment_uuids)
      |> MapSet.new()
    )
  end

  defp comment_tree_uuids(comments) when is_list(comments) do
    Enum.flat_map(comments, fn comment ->
      [comment.uuid | comment_tree_uuids(comment.children || [])]
    end)
  end

  defp reaction_active?(comment_uuids, comment_uuid) do
    MapSet.member?(comment_uuids, comment_uuid)
  end

  # Rewrites @ and # tokens as markdown for the person reading. A no-op
  # when core is too old to have mentions, or the text has none.
  defp resolve_mentions(content, assigns) do
    # Takes the LiveComponent's own assigns (`render_bodies/1`). It used to
    # be called from `render_comment/1`, a FUNCTION component that sees only
    # its declared attrs: handed that component's assigns, it read `pk_scope`
    # and `withhold_mention_titles` as nil, and because these are bracket
    # lookups it failed silently — the withhold feature was a no-op, and a
    # nil scope made `Mentions.visible/3` fail closed, so every mention
    # rendered locked WITH its title still printed, the exact leak
    # withholding exists to prevent.
    PhoenixKit.Mentions.to_markdown(
      content,
      scope: assigns[:pk_scope],
      user_uuid: assigns[:current_user] && assigns.current_user.uuid,
      withhold_titles: assigns[:withhold_mention_titles] == true
    )
  rescue
    _ -> content
  end

  @doc false
  # Where a notification about this comment takes its reader: the page of the
  # record it is on (core's `ResourceLinks`, the same resolution the
  # moderation page links with), with the annotation for a file's comment,
  # and the comment's own anchor. `nil` when the record has no page — core
  # then sends the notification without a link rather than a wrong one, and
  # drops anything that is not a path on this site.
  @spec comment_link(map()) :: String.t() | nil
  def comment_link(%{resource_type: type, resource_uuid: uuid} = comment) do
    case PhoenixKit.ResourceLinks.resolve([comment]) do
      %{{^type, ^uuid} => %{path: path} = info} when is_binary(path) and path != "" ->
        # The record's own fragment goes (Projects' task path ends in
        # `#task-<uuid>`): a URL has ONE fragment, and the comment's anchor
        # must be all of it for the JumpToComment hook to land on it.
        info
        |> PhoenixKit.ResourceLinks.url()
        |> without_fragment()
        |> with_annotation(comment)
        |> Kernel.<>("#pk-comment-" <> comment.uuid)

      _ ->
        nil
    end
  rescue
    _ -> nil
  catch
    :exit, _ -> nil
  end

  def comment_link(_comment), do: nil

  defp without_fragment(url) when is_binary(url), do: url |> String.split("#", parts: 2) |> hd()
  defp without_fragment(url), do: url

  @doc false
  # A file's comment is about one annotation on it: the page opens on it. Only
  # a real uuid is appended — the metadata is the client's, and the result is
  # an href an admin clicks, so a crafted value must not add query params or a
  # fragment. No page (`nil` from `ResourceLinks.url/1`) stays no page.
  @spec with_annotation(String.t() | nil, map()) :: String.t() | nil
  def with_annotation(url, %{resource_type: "file", metadata: %{} = metadata})
      when is_binary(url) do
    with uuid when is_binary(uuid) <- Map.get(metadata, "annotation_uuid"),
         {:ok, valid} <- Ecto.UUID.cast(uuid) do
      sep = if String.contains?(url, "?"), do: "&", else: "?"
      url <> sep <> "annotation=" <> valid
    else
      _ -> url
    end
  end

  def with_annotation(url, _comment) when is_binary(url) or is_nil(url), do: url

  # A full scope for the person reading, so a handler can answer questions
  # that need permissions (a site admin sees more than their memberships).
  # nil for an anonymous reader, which resolves to "sees nothing private".
  defp viewer_scope(nil), do: nil

  defp viewer_scope(user) do
    Scope.for_user(user)
  rescue
    _ -> nil
  catch
    :exit, _ -> nil
  end

  # Heuristic for "this comment body is long enough to clamp + offer Read more":
  # several lines, or a long single block that would wrap past the clamp.
  defp long_comment?(content) when is_binary(content) do
    trimmed = String.trim(content)
    String.length(trimmed) > 280 or length(String.split(trimmed, "\n")) > 4
  end

  defp long_comment?(_content), do: false

  # The same wrapper `Markdown.comment_markdown/1` draws, around a body
  # already rendered and sanitised by `render_bodies/1`.
  attr(:html, :string, required: true)
  attr(:class, :string, default: "")

  defp comment_body(assigns) do
    ~H"""
    <div class={["pk-comment-md max-w-none text-sm", @class]}>{Phoenix.HTML.raw(@html)}</div>
    """
  end

  # A comment the stored bodies do not have yet (none should be: every load
  # renders them) is rendered here, through the same sanitiser.
  defp comment_body_html(ctx, comment) do
    Map.get_lazy(ctx[:rendered_bodies] || %{}, comment.uuid, fn ->
      Markdown.render_markdown(comment.content)
    end)
  end

  attr(:comment, :map, required: true)
  attr(:current_user, :map, required: true)
  attr(:myself, :any, required: true)
  attr(:component_id, :string, required: true)
  attr(:editing_uuid, :string, default: nil)
  attr(:editing_content, :string, default: "")
  attr(:comment_decorations, :map, default: %{})
  attr(:editing_decoration_uuid, :any, default: nil)
  attr(:editing_decoration_value, :string, default: "")
  attr(:show_likes, :boolean, default: true)
  attr(:liked_comment_uuids, :any, required: true)
  attr(:disliked_comment_uuids, :any, required: true)
  attr(:reply_to, :string, default: nil)
  # Full component assigns, forwarded so the inline reply form can reuse
  # composer_form/1 (Leaf editor, attach menu, GIF picker, audio, char
  # counter). Threaded through the recursive children call below.
  attr(:ctx, :map, required: true)

  defp render_comment(assigns) do
    decoration = find_decoration_for_comment(assigns.comment, assigns.comment_decorations)

    # Convenience: the pre-existing data-annotation-uuid attr on the
    # rendered wrapper. Kept for callers that target shapes via that
    # selector (predates the decoration refactor). A string or nothing: an
    # attribute cannot print a map, and rows stored before
    # `client_metadata/2` kept to strings may hold one.
    annotation_uuid =
      case assigns.comment.metadata do
        %{"annotation_uuid" => value} when is_binary(value) -> value
        _ -> nil
      end

    assigns =
      assigns
      |> assign(:decoration, decoration)
      |> assign(:annotation_uuid, annotation_uuid)
      |> assign(
        :decoration_editing?,
        decoration && match?({_, _}, assigns.editing_decoration_uuid) &&
          assigns.editing_decoration_uuid ==
            {decoration.metadata_key, assigns.comment.uuid}
      )

    ~H"""
    <%!-- The id is the target of a link to this comment (`#pk-comment-…`,
         what a mention notification links to); the thread's
         `PhoenixKitCommentsJumpToComment` hook brings it into view.
         `scroll-mt-20` keeps it clear of a sticky header. --%>
    <div
      id={"pk-comment-#{@comment.uuid}"}
      data-comment-uuid={@comment.uuid}
      data-annotation-uuid={@annotation_uuid}
      class={[
        "scroll-mt-20",
        # A reply hangs off a line under the centre of its parent's 24px
        # avatar (ml-[11px] + the 2px line), not past the parent's text:
        # the text was indented twice (2026-11-02).
        if(@comment.depth > 0,
          do: "ml-[11px] mt-1 border-l-2 border-base-200 pl-3",
          else: "py-2"
        )
      ]}
    >
      <div class="min-w-0">
        <%!-- The hover group is the comment itself, not its replies: hovering
             a reply showed the parent's actions too (2026-11-02). --%>
        <div class="group/comment min-w-0">
        <%!-- Any comment that is not published is here only as the parent of
             published replies (`get_comment_tree/3`): deleted, hidden or
             pending, it shows as the same placeholder. The one exception is
             the reader's own comment waiting for approval, shown to them
             whole and marked. --%>
        <%= if @comment.status != "published" and not own_pending?(@comment, @current_user) do %>
          <div class="text-sm text-base-content/50 italic py-1">{gettext("[removed]")}</div>
        <% else %>
        <%!-- One line (the compact look, 2026-10-31): a small avatar, the  --%>
        <%!-- name and the time, and the actions at the right — quiet until --%>
        <%!-- the row is hovered or focused, always shown on touch. The     --%>
        <%!-- name truncates before the actions are squeezed out.           --%>
        <% acting_mode = acting_mode(@comment, @ctx[:acting_view]) %>
        <div class="flex items-center gap-2 text-sm min-w-0">
          <.comment_avatar
            comment={@comment}
            person={acting_mode == :person}
            gravatar={@ctx.gravatar?}
          />
          <%!-- `data-acting-person` is there only when the header names the
               person who wrote for an organization ("person" or "both"). --%>
          <span
            class="font-medium truncate min-w-0"
            data-comment-author
            data-acting-person={acting_mode != :organization && to_string(acting_mode)}
          >
            {header_name(@comment, acting_mode)}
          </span>
          <span
            :if={@comment.status == "pending"}
            data-awaiting-approval
            class="badge badge-warning badge-xs shrink-0 whitespace-nowrap"
            title={
              gettext(
                "Waiting for a moderator. Until it is approved, only you can see this comment."
              )
            }
          >
            {gettext("Awaiting approval")}
          </span>
          <%!-- Kept current in the browser ("now", "1 min ago", … in the
               page's language): a stuck "0s ago" read as broken (the boss,
               2026-11-02). The server's text is the first paint. --%>
          <span
            id={"pk-comment-time-#{@component_id}-#{@comment.uuid}"}
            phx-hook="PhoenixKitCommentsTimeAgo"
            data-locale={Gettext.get_locale(PhoenixKitComments.Gettext)}
            class="shrink-0"
          >
            <.time_ago
              datetime={@comment.inserted_at}
              class="text-xs text-base-content/50 whitespace-nowrap"
            />
          </span>
          <div class="ml-auto flex items-center gap-0.5 shrink-0">
            <button
              :if={
                @comment.status == "published" and @ctx.can_post? and
                  @ctx.composer_position != nil and reply_fits?(@comment, @ctx.max_depth)
              }
              type="button"
              phx-click="reply_to"
              phx-value-id={@comment.uuid}
              phx-target={@myself}
              title={gettext("Reply")}
              aria-label={gettext("Reply")}
              class="btn btn-ghost btn-xs btn-square opacity-0 group-hover/comment:opacity-100 focus-visible:opacity-100 [@media(hover:none)]:opacity-100 transition-opacity"
            >
              <.icon name="hero-arrow-uturn-left" class="w-3.5 h-3.5" />
            </button>
            <%= if @show_likes and @comment.status == "published" do %>
              <.reaction_button
                event="toggle_like"
                icon="hero-hand-thumb-up"
                label={gettext("Like")}
                count={@comment.like_count || 0}
                active={reaction_active?(@liked_comment_uuids, @comment.uuid)}
                comment_uuid={@comment.uuid}
                current_user={@current_user}
                myself={@myself}
              />
              <.reaction_button
                event="toggle_dislike"
                icon="hero-hand-thumb-down"
                label={gettext("Dislike")}
                count={@comment.dislike_count || 0}
                active={reaction_active?(@disliked_comment_uuids, @comment.uuid)}
                comment_uuid={@comment.uuid}
                current_user={@current_user}
                myself={@myself}
              />
            <% end %>
          <%!-- "…" actions menu — Edit / Delete live here, top right,     --%>
          <%!-- revealed on hover (focus-within keeps an OPEN menu and     --%>
          <%!-- keyboard users visible) so a card at rest is just          --%>
          <%!-- author / body / reactions.                                  --%>
          <% may_edit = can_edit_comment?(@current_user, @comment, @ctx.viewer_moderates?) %>
          <% may_delete = can_delete_comment?(@current_user, @comment, @ctx.viewer_moderates?) %>
          <%= if may_edit or may_delete do %>
            <%!-- `[@media(hover:none)]` is the touch escape hatch: a device --%>
            <%!-- with no hover never matches `group-hover`, so Edit and     --%>
            <%!-- Delete were unreachable on a phone or tablet — the control --%>
            <%!-- rendered, at zero opacity, and nothing the user could do   --%>
            <%!-- revealed it. Coarse pointers get the row at rest.          --%>
            <div class="dropdown dropdown-end shrink-0 opacity-0 group-hover/comment:opacity-100 focus-within:opacity-100 [@media(hover:none)]:opacity-100 transition-opacity">
              <div
                tabindex="0"
                role="button"
                class="btn btn-ghost btn-xs btn-square"
                aria-label={gettext("Comment actions")}
              >
                <.icon name="hero-ellipsis-horizontal" class="w-4 h-4" />
              </div>
              <ul
                tabindex="0"
                class="dropdown-content menu menu-sm bg-base-100 rounded-box z-20 w-40 p-1 shadow"
              >
                <%!-- The dropdown is focus-driven (daisyUI), and LiveView's --%>
                <%!-- patch doesn't move focus — so after Edit opens the form  --%>
                <%!-- or Delete removes the card, the menu would just stay     --%>
                <%!-- open. Blurring on click closes it the moment an action   --%>
                <%!-- is chosen (before the data-confirm dialog, which is      --%>
                <%!-- fine either way the user answers). `data-pkc-blur` is    --%>
                <%!-- handled by one listener in phoenix_kit_comments.js: an   --%>
                <%!-- inline `onclick` is blocked by a nonce-based CSP.        --%>
                <li :if={may_edit}>
                  <button
                    phx-click="edit_comment"
                    phx-value-id={@comment.uuid}
                    phx-target={@myself}
                    data-pkc-blur
                  >
                    <.icon name="hero-pencil-square" class="w-4 h-4" /> {gettext("Edit")}
                  </button>
                </li>
                <li :if={may_delete}>
                  <button
                    phx-click="delete_comment"
                    phx-disable-with={gettext("Deleting…")}
                    phx-value-id={@comment.uuid}
                    phx-target={@myself}
                    class="text-error"
                    data-confirm={gettext("Are you sure you want to delete this comment?")}
                    data-pkc-blur
                  >
                    <.icon name="hero-trash" class="w-4 h-4" /> {gettext("Delete")}
                  </button>
                </li>
              </ul>
            </div>
          <% end %>
          </div>
        </div>

        <%!-- Everything under the name line sits indented to the name, past
             the avatar. --%>
        <div class="pl-8 min-w-0">
        <%!-- Decoration label (when this comment matches an entry in   --%>
        <%!-- :comment_decorations). Sits BETWEEN the user-info         --%>
        <%!-- header and the comment body so the hierarchy reads:       --%>
        <%!-- who/when → topic → comment.                                --%>
        <%!--                                                            --%>
        <%!-- Read-only when the decoration's `:on_save` is nil;        --%>
        <%!-- click-to-edit when set. The pencil icon only appears on   --%>
        <%!-- hover so the header doesn't shout "edit me" until the     --%>
        <%!-- user reaches it.                                           --%>
        <%!--                                                            --%>
        <%!-- Suppressed during comment-edit (@editing_uuid matches) —  --%>
        <%!-- the unified edit form below carries its own label input.  --%>
        <%= if @decoration && @editing_uuid != @comment.uuid do %>
          <div class="mt-1 mb-1">
            <%= if @decoration_editing? do %>
              <.form
                for={%{}}
                id={"decoration-form-#{@component_id}-#{@comment.uuid}"}
                phx-submit="save_decoration"
                phx-target={@myself}
                class="flex items-center gap-2"
              >
                <input type="hidden" name="uuid" value={@comment.uuid} />
                <input
                  type="text"
                  name="label"
                  value={@editing_decoration_value}
                  maxlength="200"
                  phx-mounted={JS.focus()}
                  phx-keydown="cancel_decoration_edit"
                  phx-key="escape"
                  phx-target={@myself}
                  class="input input-sm flex-1 text-base font-bold"
                />
                <button
                  type="submit"
                  phx-disable-with={gettext("Saving…")}
                  class="btn btn-primary btn-xs"
                >
                  <.icon name="hero-check" class="w-3.5 h-3.5" />
                </button>
                <button
                  type="button"
                  phx-click="cancel_decoration_edit"
                  phx-target={@myself}
                  class="btn btn-ghost btn-xs"
                >
                  <.icon name="hero-x-mark" class="w-3.5 h-3.5" />
                </button>
              </.form>
            <% else %>
              <div
                class={[
                  "group flex items-center gap-1",
                  @decoration.on_save && "cursor-pointer"
                ]}
                phx-click={@decoration.on_save && "begin_decoration_edit"}
                phx-value-uuid={@comment.uuid}
                phx-target={@myself}
              >
                <h4 class={[
                  "text-base font-bold break-words flex-1 min-w-0",
                  @decoration.on_save && "group-hover:text-primary transition-colors"
                ]}>
                  {@decoration.label}
                </h4>
                <%= if @decoration.on_save do %>
                  <.icon
                    name="hero-pencil-square"
                    class="w-3.5 h-3.5 opacity-0 group-hover:opacity-60 [@media(hover:none)]:opacity-60 shrink-0 transition-opacity"
                  />
                <% end %>
              </div>
            <% end %>
            <hr class="mt-1 border-base-300" />
          </div>
        <% end %>

        <%!-- Comment Content (or Edit Form) --%>
        <%= if @editing_uuid == @comment.uuid do %>
          <.form
            for={%{}}
            id={"comment-edit-form-#{@component_id}-#{@comment.uuid}"}
            phx-submit="save_edit"
            phx-target={@myself}
            class="mt-1 space-y-2"
          >
            <%!-- When this comment has a decoration with an `on_save`    --%>
            <%!-- action, the edit form opens label + body together.      --%>
            <%!-- Save writes both: comment content through the normal    --%>
            <%!-- `do_save_edit/4` path, the label via send_update to the --%>
            <%!-- parent once that edit has succeeded. The standalone     --%>
            <%!-- click-the-label flow above stays as a shortcut for      --%>
            <%!-- "just rename, don't re-edit the body."                   --%>
            <%= if @decoration && @decoration.on_save do %>
              <input
                type="text"
                name="label"
                value={@editing_decoration_value}
                maxlength="200"
                placeholder={gettext("Title")}
                class="input input-sm w-full text-base font-bold"
              />
              <hr class="border-base-300" />
            <% end %>
            <%!-- Edit body. Leaf when available, plain textarea fallback. --%>
            <%!-- Editor id encodes the comment uuid so morphdom remounts  --%>
            <%!-- a fresh Leaf when the user opens edit on a different     --%>
            <%!-- comment. Save reads from socket.assigns.editing_content   --%>
            <%!-- (kept fresh via :leaf_changed events).                   --%>
            <%!-- An edit has no attachments: a pasted file is refused with a
                 message rather than written into the text. --%>
            <div
              id={"comment-edit-paste-#{@component_id}-#{@comment.uuid}"}
              phx-hook="PhoenixKitCommentsPasteFiles"
              phx-target={@ctx.myself}
              data-attachments="false"
              data-refuse="editing"
            >
            <%= if @ctx.leaf_editor? do %>
              <.live_component
                module={Leaf}
                id={edit_editor_id(@component_id, @comment.uuid)}
                content={@editing_content || ""}
                mode={@ctx.editor_mode}
                notify={if @ctx.leaf_notify?, do: {__MODULE__, @ctx.id}}
                mentions={@ctx.leaf_notify? and @ctx.mentions_on}
                suggestions={
                  if @ctx.leaf_notify? and @ctx.mentions_on, do: leaf_mention_suggestions(@ctx.mention_records), else: []
                }
                preset={:advanced}
                placeholder={gettext("Edit your comment...")}
                height="auto"
                min_height="4.5rem"
                max_height="16rem"
                debounce={400}
                upload_handler={nil}
                sync_input_name="content"
                loading_preset={:random}
                loading_text={nil}
                script_nonce={PhoenixKitComments.Web.CSP.nonce(:script) || ""}
                style_nonce={PhoenixKitComments.Web.CSP.nonce(:style)}
              />
            <% else %>
              <textarea
                name="content"
                class="textarea w-full"
                rows="3"
                phx-hook={@ctx.textarea_mentions && "MentionInput"}
                data-mention-target={@ctx.textarea_mentions == :component && @ctx.myself}
                id={@ctx.textarea_mentions && "#{@ctx.id}-edit-comment"}
              ><%= @editing_content %></textarea>
            <% end %>
            </div>
            <.notice ctx={@ctx} place={:edit} />
            <div class="flex flex-wrap justify-end gap-2">
              <button
                type="button"
                phx-click="cancel_edit"
                phx-target={@myself}
                class="btn btn-ghost btn-sm"
              >
                {gettext("Cancel")}
              </button>
              <button
                type="submit"
                phx-disable-with={gettext("Saving…")}
                class="btn btn-primary btn-sm"
              >
                <.icon name="hero-check" class="w-4 h-4 mr-1" /> {gettext("Save")}
              </button>
            </div>
          </.form>
        <% else %>
          <%= if @comment.content && @comment.content != "" do %>
            <% expanded = MapSet.member?(@ctx.expanded_comments, @comment.uuid) %>
            <% is_long = long_comment?(@comment.content) %>
            <div class="text-sm text-base-content break-words pk-comment-md">
              <%!-- Rendered once per load for THIS reader (`render_bodies/1`):
                   mentions resolve to a link if they may open it, the
                   author's words if it's gone, "no access" if it isn't
                   theirs. --%>
              <.comment_body
                html={comment_body_html(@ctx, @comment)}
                class={if(is_long and not expanded, do: "line-clamp-4", else: "")}
              />
            </div>
            <button
              :if={is_long}
              type="button"
              phx-click="toggle_comment_expanded"
              phx-value-uuid={@comment.uuid}
              phx-target={@myself}
              class="mt-0.5 inline-flex items-center gap-0.5 text-xs font-semibold text-primary hover:underline"
            >
              {if expanded, do: gettext("Show less"), else: gettext("Read more")}
              <.icon
                name={if expanded, do: "hero-chevron-up-mini", else: "hero-chevron-down-mini"}
                class="w-4 h-4"
              />
            </button>
          <% end %>
          <%= if gif = comment_gif(@comment) do %>
            <div class="mt-1">
              <img
                src={gif["url"]}
                loading="lazy"
                alt={gettext("GIF")}
                class="rounded-lg max-w-[12rem] w-auto h-auto max-h-40 object-contain"
              />
            </div>
          <% end %>

          <%= if comment_media(@comment) != [] do %>
            <%!-- A strip: pictures as thumbnails keeping their proportions
                 (open full size on click), other files as chips. --%>
            <div class="mt-1 flex flex-wrap items-end gap-2">
              <%= for media <- comment_media(@comment) do %>
                <.render_attachment media={media} />
              <% end %>
            </div>
          <% end %>
        <% end %>

        </div>
        <% end %>
        </div>

        <div class="min-w-0">
        <div class="pl-8"><.notice ctx={@ctx} place={{:comment, @comment.uuid}} class="mt-1" /></div>

        <%!-- Nested Comments (Replies) --%>
        <%= if @comment.children && length(@comment.children) > 0 do %>
          <div class="mt-1 space-y-1">
            <%= for child <- @comment.children do %>
              <.render_comment
                comment={child}
                current_user={@current_user}
                myself={@myself}
                component_id={@component_id}
                editing_uuid={@editing_uuid}
                editing_content={@editing_content}
                comment_decorations={@comment_decorations}
                editing_decoration_uuid={@editing_decoration_uuid}
                editing_decoration_value={@editing_decoration_value}
                show_likes={@show_likes}
                liked_comment_uuids={@liked_comment_uuids}
                disliked_comment_uuids={@disliked_comment_uuids}
                reply_to={@reply_to}
                ctx={@ctx}
              />
            <% end %>
          </div>
        <% end %>

        <%!-- The reply box under the replies already there, where the new
             reply will show up (the boss, 2026-11-01). --%>
        <%= if @reply_to == @comment.uuid do %>
          <div class="mt-2 ml-[11px] border-l-2 border-primary/40 pl-3">
            <div class="text-xs font-medium text-base-content/60 mb-1">{gettext("Replying here")}</div>
            <%!-- Same composer body as the top/bottom "Write comment"     --%>
            <%!-- form (Leaf editor + attach menu + GIF picker + audio),   --%>
            <%!-- scoped to this comment's reply editor id. Replies now    --%>
            <%!-- reach feature parity with top-level comments.             --%>
            <.composer_form
              ctx={@ctx}
              editor_id={reply_editor_id(@component_id, @comment.uuid)}
              suffix={@comment.uuid}
              placeholder={gettext("Write a reply...")}
              submit_label={gettext("Post Reply")}
            />
          </div>
        <% end %>
        </div>
      </div>
    </div>
    """
  end

  # The author's face at 24px. A comment posted AS THE PROJECT
  # (`attribution_mode: "project"`) speaks for the project, not the person,
  # so it gets the project mark instead of the poster's avatar. A personal
  # comment has a frozen `author_display_name` too (the name it was signed
  # with), which once gave every person the project's buildings (the boss,
  # 2026-11-02): the name is not the test, the mode is.
  #
  # `person`: the header names the person who wrote for an organization
  # (`acting_person: :person`), so the face is theirs — when they still
  # exist; a deleted person leaves a name and no face.
  attr(:comment, :map, required: true)
  attr(:person, :boolean, default: false)
  attr(:gravatar, :boolean, required: true)

  defp comment_avatar(%{person: true, comment: %{acting_user: %User{}}} = assigns) do
    ~H"""
    <.user_avatar
      user={@comment.acting_user}
      name={Comment.acting_person_name(@comment)}
      gravatar={@gravatar}
      size="xs"
      class="shrink-0"
    />
    """
  end

  defp comment_avatar(%{person: true} = assigns) do
    ~H"""
    <.icon name="hero-user-circle" class="w-6 h-6 text-base-content/40 shrink-0" />
    """
  end

  defp comment_avatar(%{comment: %{attribution_mode: "project"}} = assigns) do
    ~H"""
    <span class="w-6 h-6 rounded-full bg-base-200 flex items-center justify-center shrink-0">
      <.icon name="hero-building-office-2" class="w-3.5 h-3.5 text-base-content/60" />
    </span>
    """
  end

  defp comment_avatar(%{comment: %{user: %User{} = _user}} = assigns) do
    ~H"""
    <.user_avatar
      user={@comment.user}
      name={author_name(@comment)}
      gravatar={@gravatar}
      size="xs"
      class="shrink-0"
    />
    """
  end

  defp comment_avatar(assigns) do
    ~H"""
    <.icon name="hero-user-circle" class="w-6 h-6 text-base-content/40 shrink-0" />
    """
  end

  # A like/dislike: shown at rest only when it has a count or is the
  # viewer's own; otherwise it waits with the other actions for a hover.
  attr(:event, :string, required: true)
  attr(:icon, :string, required: true)
  attr(:label, :string, required: true)
  attr(:count, :integer, required: true)
  attr(:active, :boolean, required: true)
  attr(:comment_uuid, :string, required: true)
  attr(:current_user, :any, required: true)
  attr(:myself, :any, required: true)

  defp reaction_button(assigns) do
    ~H"""
    <button
      type="button"
      phx-click={@event}
      phx-value-id={@comment_uuid}
      phx-target={@myself}
      disabled={is_nil(@current_user)}
      title={@label}
      aria-label={@label}
      aria-pressed={to_string(@active)}
      class={[
        "btn btn-xs gap-0.5 px-1.5",
        if(@active, do: "btn-primary btn-soft", else: "btn-ghost text-base-content/60"),
        @count == 0 and not @active &&
          "opacity-0 group-hover/comment:opacity-100 focus-visible:opacity-100 [@media(hover:none)]:opacity-100 transition-opacity"
      ]}
    >
      <.icon name={@icon} class="w-3.5 h-3.5" />
      <span :if={@count > 0} class="text-xs">{@count}</span>
    </button>
    """
  end

  attr(:media, :map, required: true)

  # Public for the moderation page's comment window, which shows the
  # attachments the way the thread does.
  @doc false
  def render_attachment(%{media: %{file: %{file_type: "image"} = file}} = assigns) do
    assigns = assign(assigns, :src, signed_url(file, "medium"))

    ~H"""
    <a
      href={signed_url(@media.file, "original")}
      target="_blank"
      rel="noopener"
      class="block"
    >
      <img
        src={@src}
        loading="lazy"
        alt={@media.caption || @media.file.original_file_name}
        class="rounded-lg w-auto h-auto max-w-[12rem] max-h-32 object-contain bg-base-200"
      />
    </a>
    """
  end

  def render_attachment(%{media: %{file: %{file_type: "video"} = file}} = assigns) do
    assigns =
      assigns
      |> assign(:src, signed_url(file, "original"))
      |> assign(:poster, signed_url(file, "video_thumbnail"))

    ~H"""
    <video controls preload="metadata" poster={@poster} class="rounded-lg max-w-xs w-full h-auto">
      <source src={@src} type={@media.file.mime_type} />
      {gettext("Your browser does not support video playback.")}
    </video>
    """
  end

  def render_attachment(%{media: %{file: %{file_type: "audio"} = file}} = assigns) do
    assigns = assign(assigns, :src, signed_url(file, "original"))

    ~H"""
    <audio controls preload="metadata" class="w-full max-w-xs h-9">
      <source src={@src} type={@media.file.mime_type} />
      {gettext("Your browser does not support audio playback.")}
    </audio>
    """
  end

  def render_attachment(%{media: %{file: file}} = assigns) do
    assigns =
      assigns
      |> assign(:href, signed_url(file, "original"))
      |> assign(:size_kb, div(file.size || 0, 1024))

    ~H"""
    <a
      href={@href}
      download={@media.file.original_file_name}
      class="inline-flex items-center gap-2 px-2 py-1 bg-base-200 rounded hover:bg-base-300 max-w-[16rem]"
    >
      <.icon name="hero-document-arrow-down" class="w-4 h-4 shrink-0" />
      <div class="min-w-0">
        <div class="text-xs font-medium truncate">{@media.file.original_file_name}</div>
        <div class="text-[0.65rem] text-base-content/60">
          {gettext("%{size} KB", size: @size_kb)}
        </div>
      </div>
    </a>
    """
  end

  defp signed_url(%{uuid: uuid}, variant),
    do: URLSigner.signed_url(to_string(uuid), variant)

  defp comment_media(%{media: media}) when is_list(media), do: media
  defp comment_media(_), do: []

  # A decoration write forwards to the HOST component (`on_save`), which then
  # renames one of its own records — so this is a write on somebody else's
  # data with nothing but the pencil icon in front of it. Neither handler
  # checked anything at all: a logged-out visitor could push `save_decoration`
  # at the component and rename any annotation on the page, and the
  # `send_update` the host receives is byte-identical to a legitimate one.
  #
  # Gated on the same rule as editing the comment itself, which is the
  # closest existing answer to "may this person change what this comment
  # says".
  defp decoration_if_permitted(comment_uuid, socket) do
    with %{} = decoration <- find_decoration_for_comment_uuid(comment_uuid, socket),
         %{} = comment <- find_comment_in_tree(socket.assigns.comments, comment_uuid),
         true <- can_edit_comment?(socket, comment) do
      decoration
    else
      _ -> nil
    end
  end

  # Edit and delete share one rule: the author, or someone who moderates this
  # record by the SAME rule as the moderation page (`comments.moderate_all`,
  # or the base key plus the handler's `moderatable_resources/2`). Not the
  # Owner/Admin role: that let a role holder rewrite or delete anyone's
  # comment from inside a thread the moderation page would not show them.
  #
  # Two arities on purpose. The 2-arity form takes the socket and is the
  # event-time boundary: it asks the handler afresh. The 3-arity form is the
  # render path, fed the per-update `viewer_moderates?` assign, so a long
  # thread does not ask the handler once per comment on every re-render.
  defp can_edit_comment?(socket, comment), do: may_change_comment?(socket, comment)
  defp can_edit_comment?(user, comment, moderates?), do: may_change?(user, comment, moderates?)

  defp can_delete_comment?(socket, comment), do: may_change_comment?(socket, comment)

  defp can_delete_comment?(user, comment, moderates?),
    do: may_change?(user, comment, moderates?)

  defp may_change_comment?(socket, comment) do
    user = socket.assigns[:current_user]

    user != nil and
      (user.uuid == comment.user_uuid or
         viewer_moderates?(
           event_scope(socket),
           comment.resource_type,
           comment.resource_uuid
         ))
  end

  # The scope a WRITE is authorised against: the host's, which it keeps
  # current through `update/2`, or — when the host gave none — one built from
  # the database now. Never the copy cached for rendering, which would keep a
  # revoked `comments.moderate_all` working for the life of the thread.
  defp event_scope(socket), do: assigns_event_scope(socket.assigns)

  defp assigns_event_scope(assigns) do
    if assigns[:host_pk_scope?],
      do: assigns[:pk_scope],
      else: viewer_scope(assigns[:current_user])
  end

  defp render_scope(%{host_pk_scope?: true} = assigns), do: assigns[:pk_scope]

  defp render_scope(assigns), do: viewer_scope(assigns[:current_user])

  defp may_change?(nil, _comment, _moderates?), do: false
  defp may_change?(user, comment, moderates?), do: user.uuid == comment.user_uuid or moderates?

  defp viewer_moderates?(nil, _type, _uuid), do: false

  defp viewer_moderates?(scope, type, uuid),
    do: PhoenixKitComments.may_moderate_resource?(scope, type, uuid)

  # Only a GIF that Giphy serves: the picker stores no other, but a host that
  # forwards a client's `"metadata"` to `create_comment/4` can be handed any
  # address, and an image is fetched by every reader's browser.
  defp comment_gif(%{metadata: metadata}) when is_map(metadata) do
    case Map.get(metadata, "giphy") do
      %{"url" => url} = gif when is_binary(url) ->
        if PhoenixKitComments.giphy_url?(url), do: gif

      _ ->
        nil
    end
  end

  defp comment_gif(_), do: nil

  # What a refused changeset tells the person. This used to print the first
  # error as `"#{humanize(field)} #{msg}"`: an English field name, an English
  # message, and its `%{count}` never filled in ("Content should be at most
  # %{count} character(s)"). Only the comment's text is the person's to fix,
  # so only its errors are worded, each as a whole sentence; anything else (a
  # missing user, a resource type too long, a bare "is invalid" that reads as
  # nothing on its own) gets the general failure.
  defp changeset_error_message(%Ecto.Changeset{errors: errors}, fallback) do
    case Keyword.get(errors, :content) || Keyword.get(errors, :metadata) do
      {_msg, opts} when is_list(opts) ->
        content_error_message(Keyword.get(opts, :validation), opts, fallback)

      _ ->
        fallback
    end
  end

  defp content_error_message(validation, _opts, _fallback)
       when validation in [:content_or_media, :required],
       do: gettext("Comment can't be empty")

  defp content_error_message(:null_byte, _opts, _fallback), do: null_byte_message()

  defp content_error_message(:length, opts, _fallback),
    do: too_long_message(Keyword.get(opts, :count, PhoenixKitComments.get_max_length()))

  defp content_error_message(_validation, _opts, fallback), do: fallback

  defp attachment_icon("image/" <> _), do: "hero-photo"
  defp attachment_icon("video/" <> _), do: "hero-film"
  defp attachment_icon("audio/" <> _), do: "hero-musical-note"
  defp attachment_icon(_), do: "hero-document"

  defp upload_error_label(:too_large), do: gettext("File too large")
  defp upload_error_label(:too_many_files), do: gettext("Too many files")
  defp upload_error_label(:not_accepted), do: gettext("File type not allowed")

  defp upload_error_label(other),
    do: gettext("Upload error: %{reason}", reason: inspect(other))

  # ── Leaf editor integration ──────────────────────────────────
  # Leaf normally sends changes directly through `notify`. If disabled,
  # hosts forward them with `use PhoenixKitComments.Embed` or the handler
  # below. The form parameters alone do not include the editor text.
  #
  # ## Editor ID namespace
  #
  # The component owns the editor IDs and gates them with
  # `"pk-comments:<component_id>:..."` so the forwarder routes
  # only its own events. Other Leaf instances in the same host LV
  # (e.g. a post-content editor) are passed through unchanged via
  # `:pass`, letting the host's own handler match them.

  @doc """
  Forward a Leaf content-changed message from a host LiveView's
  `handle_info` into the comments component. Routes only events
  whose `editor_id` starts with `"pk-comments:"`; returns `:pass`
  for unrelated editors so the caller can fall through to its own
  handler.

  ## Example

      def handle_info({:leaf_changed, _} = msg, socket) do
        case PhoenixKitComments.Web.CommentsComponent.forward_leaf_event(msg, socket) do
          {:noreply, socket} -> {:noreply, socket}
          # Not a comments editor: the host's own (here, ignore it).
          :pass -> {:noreply, socket}
        end
      end

  Returns `{:noreply, socket}` on a match (already wrapped, ready
  to return from handle_info), or `:pass` when the editor isn't
  ours. Never return the `:pass` itself from `handle_info/2`:
  LiveView raises on it, so the first message from another editor
  on the page would take the host down. `use PhoenixKitComments.Embed`
  does this wiring for you.

  This is a host contract: the name, arity and return shape stay.
  """
  @spec forward_leaf_event(term(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()} | :pass
  def forward_leaf_event(
        {:leaf_changed, %{editor_id: editor_id, markdown: markdown}},
        socket
      )
      when is_binary(editor_id) do
    case parse_editor_id(editor_id) do
      {:ok, component_id, kind} ->
        Phoenix.LiveView.send_update(__MODULE__,
          id: component_id,
          leaf_content_changed: %{kind: kind, content: markdown || ""}
        )

        {:noreply, socket}

      :pass ->
        :pass
    end
  end

  # A `@` / `#` popup's question that reached the host LiveView instead of
  # the component (`notify` normally sends it straight to the component;
  # this keeps a host that forwards everything — core's
  # `CommentsForwarding`, `Embed` — answered rather than left spinning).
  # Handed on as the message `notify` would have delivered, so one clause
  # (`update(%{leaf: _}, _)`) answers both routes.
  def forward_leaf_event({:leaf_suggest, %{editor_id: editor_id}} = msg, socket)
      when is_binary(editor_id) do
    case parse_editor_id(editor_id) do
      {:ok, component_id, _kind} ->
        Phoenix.LiveView.send_update(__MODULE__, id: component_id, leaf: msg)
        {:noreply, socket}

      :pass ->
        :pass
    end
  end

  def forward_leaf_event(_msg, _socket), do: :pass

  # Parse "pk-comments:<component_id>:<kind>:<arg>" into
  # `{:ok, component_id, kind}`. The kind is `:draft` for the new-comment
  # form, `:reply` for a reply box, `:edit` for the inline edit form.
  #
  # From the RIGHT: the last two segments are ours (the kind, then a
  # position or a comment uuid, neither with a ":" in it), and everything
  # before them is the component id — which is the host's, and may hold a
  # ":" ("comments:post:42"). Split from the left, such an id made every
  # editor event `:pass`, and Post silently posted nothing.
  defp parse_editor_id("pk-comments:" <> rest) do
    case rest |> String.split(":") |> Enum.reverse() do
      [arg, kind | id_parts] when id_parts != [] and arg != "" ->
        editor_kind(kind, id_parts |> Enum.reverse() |> Enum.join(":"))

      _ ->
        :pass
    end
  end

  defp parse_editor_id(_), do: :pass

  # Draft editor ids carry their composer position ("...:draft:top" /
  # "...:draft:bottom"); the position doesn't change the forwarding kind.
  defp editor_kind(_kind, ""), do: :pass
  defp editor_kind("draft", component_id), do: {:ok, component_id, :draft}
  defp editor_kind("reply", component_id), do: {:ok, component_id, :reply}
  defp editor_kind("edit", component_id), do: {:ok, component_id, :edit}
  defp editor_kind(_kind, _component_id), do: :pass

  # ── Leaf `notify` (see `update(%{leaf: _}, _)`) ──────────────

  # What `forward_leaf_event/2` does for a host, without the host.
  defp handle_leaf(socket, {:leaf_changed, %{editor_id: editor_id} = payload}) do
    case own_editor(socket, editor_id) do
      {:ok, kind} when kind in [:draft, :reply] ->
        put_draft(socket, unescape_mention_tokens(payload[:markdown] || ""))

      {:ok, :edit} ->
        assign(socket, :editing_content, unescape_mention_tokens(payload[:markdown] || ""))

      :pass ->
        socket
    end
  end

  # The `@` / `#` popup asks what matches. Every question from one of this
  # thread's editors is answered — an empty list when mentions are off — or
  # the popup spins until it times out. `trigger`, `query` and `seq` are
  # echoed so Leaf can drop a reply to a query already typed past. An editor
  # that is not ours has no Leaf here to answer.
  defp handle_leaf(
         socket,
         {:leaf_suggest, %{editor_id: editor_id, trigger: trigger, query: query, seq: seq}}
       ) do
    if own_editor(socket, editor_id) != :pass do
      results =
        if socket.assigns[:mentions_on],
          do: socket.assigns |> mention_suggestions(trigger, query) |> transform_values(socket),
          else: []

      send_update(Leaf,
        id: editor_id,
        action: :suggestions,
        trigger: trigger,
        query: query,
        seq: seq,
        results: results
      )
    end

    socket
  end

  defp handle_leaf(socket, _message), do: socket

  # A picked suggestion goes into an edit box, so it is shown the way the
  # host shows stored text there (`text_transform`'s `:edit`).
  defp transform_values(results, socket) do
    Enum.map(results, fn
      %{value: value} = row when is_binary(value) ->
        %{row | value: transform_text(socket, :edit, value)}

      row ->
        row
    end)
  end

  # Submitted text on its way to the checks: the host's `:write`. Text already
  # over the length limit is not handed to the host at all: it is refused as
  # too long whatever the host would make of it, and the event can be sent
  # with text of any size, each reference in it a lookup for a host like
  # projects. Counted trimmed, as the longest text any check lets through.
  defp write_text(socket, text) when is_binary(text) do
    if String.length(String.trim(text)) > PhoenixKitComments.get_max_length(),
      do: text,
      else: transform_text(socket, :write, text)
  end

  defp write_text(_socket, text), do: text

  # Text within the limit as typed that the host's `:write` lengthened past
  # it (on a projects host each `#KEY-42` becomes a ~60-character token). The
  # counter under the box counts what was typed, so the plain "exceeds
  # maximum length" refusal contradicted it; this one says why.
  defp expanded_too_long?(typed, written) when is_binary(typed) and is_binary(written) do
    max = PhoenixKitComments.get_max_length()
    String.length(String.trim(typed)) <= max and String.length(String.trim(written)) > max
  end

  defp expanded_too_long?(_typed, _written), do: false

  defp expanded_too_long_message(written) do
    max = PhoenixKitComments.get_max_length()

    gettext(
      "Too long once references are expanded: the saved text would be %{length} characters, the limit is %{max}. Shorten the comment or use fewer references.",
      length: String.length(String.trim(written)),
      max: max
    )
  end

  # The host's `text_transform` (see the moduledoc) for `stage`. Whatever goes
  # wrong in the host's function, the text goes on as it was: a host bug must
  # not lose what someone wrote, or take the page down.
  @doc false
  @spec transform_text(Phoenix.LiveView.Socket.t() | map(), :write | :edit, term()) :: term()
  def transform_text(%Phoenix.LiveView.Socket{assigns: assigns}, stage, text),
    do: transform_text(assigns, stage, text)

  def transform_text(%{text_transform: fun}, stage, text)
      when is_function(fun, 2) and is_binary(text) do
    case fun.(stage, text) do
      transformed when is_binary(transformed) ->
        if String.valid?(transformed) do
          transformed
        else
          Logger.warning(
            "[PhoenixKitComments] text_transform answered bytes that are no text; text kept as written"
          )

          text
        end

      _ ->
        Logger.warning(
          "[PhoenixKitComments] text_transform answered something that is no string; text kept as written"
        )

        text
    end
  rescue
    error ->
      Logger.warning(
        "[PhoenixKitComments] text_transform raised #{inspect(error.__struct__)}; text kept as written"
      )

      text
  catch
    kind, _ ->
      Logger.warning("[PhoenixKitComments] text_transform #{kind}; text kept as written")

      text
  end

  def transform_text(_assigns, _stage, text), do: text

  defp own_editor(socket, editor_id) when is_binary(editor_id) do
    own_id = socket.assigns[:id]

    case parse_editor_id(editor_id) do
      {:ok, ^own_id, kind} -> {:ok, kind}
      _ -> :pass
    end
  end

  defp own_editor(_socket, _editor_id), do: :pass

  # Leaf's visual mode turns its HTML back into markdown, and that escapes
  # the token's `[` (and `_` in a type such as `project_task`): a picked
  # mention came back as `@\[user:…|Ada]`, which is no token — stored as
  # text, rendered raw, nobody pinged. Undone only for a complete token
  # (trigger, type, uuid, `|`, label, `]`); anything else keeps its escapes.
  # A writer who wants a token NOT to link escapes the trigger (`\@[…]`),
  # which this leaves alone.
  @escaped_mention ~r/(?<!\\)([@#])\\\[([a-z][a-z0-9_\\]*):([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})\|([^\]\n|]*)\]/

  @doc false
  @spec unescape_mention_tokens(String.t() | nil) :: String.t()
  def unescape_mention_tokens(text) when is_binary(text) do
    if String.contains?(text, ["@\\[", "#\\["]) do
      Regex.replace(@escaped_mention, text, fn _, trigger, type, uuid, label ->
        type = String.replace(type, "\\", "")
        label = String.replace(label, ~r/\\([\\`*_{}()#+\-.!~<>])/, "\\1")
        "#{trigger}[#{type}:#{uuid}|#{label}]"
      end)
    else
      text
    end
  end

  def unescape_mention_tokens(_), do: ""

  @mention_limit 8

  # The popup's two triggers. `@` opens on the bare trigger (people are few
  # and the list is the point); `#` waits for a letter, so a markdown
  # heading (`# Title`) never opens it. Neither keeps the trigger: the value
  # inserted is core's finished token, which carries its own `@` / `#`.
  @doc false
  def leaf_mention_suggestions(records \\ true) do
    people = [
      %{
        trigger: "@",
        token: ~S"[\p{L}\p{N}_.+@-]",
        min_chars: 0,
        max_length: 60,
        max_results: @mention_limit,
        keep_trigger: false,
        label: pgettext("mentions", "People")
      }
    ]

    records_too = [
      %{
        trigger: "#",
        first_char: ~S"\p{L}",
        token: ~S"[\p{L}\p{N}_.-]",
        min_chars: 1,
        max_length: 60,
        max_results: @mention_limit,
        keep_trigger: false,
        label: pgettext("mentions", "Records")
      }
    ]

    if records == false, do: people, else: people ++ records_too
  end

  # What the popup offers for `trigger` + `query`, as Leaf's rows, each
  # `value` the token core would insert from a textarea. Core's search runs
  # with the scope of the person typing (a handler answers for a scope, not
  # a uuid — a site admin sees more than their own memberships). For `@` the
  # host's `mention_people` come first, in its order and narrowed by the
  # query, then core's search, each person once. A thread that limits who can
  # be mentioned (`PhoenixKitComments.mentionable/3`) limits both. No viewer, an
  # unknown trigger, a raise or an exit: nothing.
  @doc false
  @spec mention_suggestions(map(), String.t(), String.t() | nil) :: [map()]
  def mention_suggestions(%{mention_records: false}, "#", _query), do: []

  def mention_suggestions(%{current_user: %{uuid: user_uuid}} = assigns, trigger, query)
      when trigger in ["@", "#"] do
    kind = if trigger == "@", do: :user, else: :resource
    query = to_string(query)
    scope = assigns_event_scope(assigns)
    people = if kind == :user, do: others_in_thread(assigns, scope), else: :all

    found =
      PhoenixKit.Mentions.search(
        kind,
        query,
        [scope: scope, user_uuid: user_uuid, limit: @mention_limit] ++ people_opts(people)
      )

    # Filtered here too: a core older than `only:` ignores it.
    (host_people(assigns, kind, query) ++ found)
    |> Enum.filter(&(kind == :resource or in_thread?(people, &1[:uuid])))
    |> Enum.uniq_by(&{&1[:type], to_string(&1[:uuid])})
    |> Enum.flat_map(&mention_result(kind, &1))
    |> Enum.take(@mention_limit)
  rescue
    _ -> []
  catch
    :exit, _ -> []
  end

  def mention_suggestions(_assigns, _trigger, _query), do: []

  defp host_people(assigns, :user, query) do
    q = query |> String.trim() |> String.downcase()

    assigns
    |> Map.get(:mention_people)
    |> List.wrap()
    |> Enum.filter(fn
      %{uuid: uuid, title: title} when is_binary(uuid) and is_binary(title) ->
        q == "" or String.contains?(String.downcase(title), q)

      _ ->
        false
    end)
    |> Enum.map(&Map.put(&1, :type, "user"))
  end

  defp host_people(_assigns, _kind, _query), do: []

  defp mention_result(kind, result) do
    case mention_token(kind, result) do
      nil ->
        []

      token ->
        [
          %{
            value: token,
            label: to_string(result[:title] || ""),
            sublabel: to_string(result[:subtitle] || ""),
            icon: if(kind == :user, do: "hero-user", else: "hero-hashtag")
          }
          |> put_face(kind, result[:avatar])
        ]
    end
  end

  # A person's photo or initials, in place of the icon (`UserInfo.avatar_brief/3`).
  # Leaf reads `url` and `initials` and ignores what it does not know. It hides
  # the initials behind the picture, and Gravatar answers a transparent one for a
  # person without a photo: an empty circle, so that address is left out.
  defp put_face(row, :user, %{} = avatar) do
    url = unless gravatar?(avatar[:url]), do: avatar[:url]

    if Enum.any?([url, avatar[:initials]], &(is_binary(&1) and &1 != "")),
      do: Map.put(row, :avatar, Map.put(avatar, :url, url)),
      else: row
  end

  defp put_face(row, _kind, _avatar), do: row

  defp gravatar?(url) when is_binary(url) do
    host = URI.parse(url).host || ""
    host == "gravatar.com" or String.ends_with?(host, ".gravatar.com")
  end

  defp gravatar?(_url), do: false

  # Core's own rule (`PhoenixKit.Mentions.Live`): a title holding the
  # token's delimiters is offered under a cleaned name rather than dropped.
  defp mention_token(kind, result) do
    build = fn title ->
      case Token.to_string(kind, to_string(result[:type]), result[:uuid], title) do
        {:ok, token} -> token
        _ -> nil
      end
    end

    title = to_string(result[:title] || "")
    build.(title) || build.(String.replace(title, ["|", "]"], " "))
  end

  # The notice, where it belongs (`put_notice/4`). Each place renders it
  # only when the notice is addressed there.
  attr(:ctx, :map, required: true)
  attr(:place, :any, required: true)
  attr(:class, :string, default: nil)

  defp notice(assigns) do
    assigns = assign(assigns, :shown, shown_notice(assigns.ctx, assigns.place))

    ~H"""
    <%!-- A success ("Comment added", "Comment deleted") is a toast at the
         top right that goes by itself (the boss, 2026-11-02: no line of
         green text to close with an ✕); a click closes it sooner. Errors
         stay where they are read, next to what failed. --%>
    <div
      :if={@shown && elem(@shown, 0) == :info}
      class="toast toast-top toast-end z-[1000] pointer-events-none"
      role="status"
      data-notice={notice_place_name(@place)}
      data-notice-kind="info"
    >
      <button
        id={"pk-comments-toast-#{@ctx[:id]}-#{@ctx[:notice_seq] || 0}"}
        type="button"
        phx-click="dismiss_notice"
        phx-target={@ctx.myself}
        class="pk-comments-toast alert alert-success shadow-lg text-sm py-2 pointer-events-auto"
      >
        <.icon name="hero-check-circle" class="w-5 h-5 shrink-0" />
        <span>{elem(@shown, 1)}</span>
      </button>
    </div>
    <div
      :if={@shown && elem(@shown, 0) != :info}
      class={[
        "flex items-start gap-2 text-sm",
        @class,
        elem(@shown, 0) == :error && "text-error",
        elem(@shown, 0) == :info && "text-success"
      ]}
      role={if elem(@shown, 0) == :error, do: "alert", else: "status"}
      data-notice={notice_place_name(@place)}
      data-notice-kind={elem(@shown, 0)}
    >
      <p class="flex-1 min-w-0">{elem(@shown, 1)}</p>
      <button
        type="button"
        phx-click="dismiss_notice"
        phx-target={@ctx.myself}
        class="btn btn-ghost btn-xs btn-square shrink-0"
        aria-label={gettext("Dismiss")}
      >
        <.icon name="hero-x-mark" class="w-4 h-4" />
      </button>
    </div>
    """
  end

  # `{kind, message}` to show at `place`, or nil. An `:uploading` notice is
  # an error only while an upload is still running.
  defp shown_notice(ctx, place) do
    case ctx[:notice] do
      {^place, :uploading, message} -> if uploads_pending?(ctx), do: {:error, message}
      {^place, kind, message} -> {kind, message}
      _ -> nil
    end
  end

  defp notice_place_name({:comment, _uuid}), do: "comment"
  defp notice_place_name(place) when is_atom(place), do: Atom.to_string(place)

  defp uploads_pending?(%{uploads: %{attachment: %{entries: entries}}}),
    do: not uploads_done?(entries)

  defp uploads_pending?(_ctx), do: false

  # Voice notes are core's `<.audio_recorder>`, one per composer: the attach
  # menu's Record item starts it (`AudioRecorder.start/2`, a `JS.dispatch` on
  # this composer's recorder, so the click itself asks for the microphone and
  # two open threads never both record), and the clip goes into this
  # component's own `:attachment` upload, staged, limited, cancelled and
  # consumed exactly like a picked file. The id carries the component's id,
  # never its CID: a CID starts again at 1 in every LiveView, and a popup
  # LiveView over a page made `start/2`'s document-wide dispatch start both
  # recorders.
  defp recorder_id(ctx, suffix) do
    # AudioRecorder.start/2 interpolates this id directly into a CSS selector.
    component = Base.url_encode64(to_string(ctx.id), padding: false)
    "audio-recorder-#{component}-#{suffix}"
  end

  # Five minutes: a voice note, not a podcast. The upload's own size limit
  # (the attachment setting) still applies on top.
  defp voice_note_max_seconds, do: 300

  defp start_recording(ctx, suffix), do: AudioRecorder.start(%JS{}, recorder_id(ctx, suffix))

  # Shared comment-form body used by both the top/bottom composer and the
  # inline reply form. Everything inside `<.form>` (editor, char counter,
  # attach menu, GIF picker, audio recorder, staged-media list, submit
  # row) is identical between the two; only the editor id, the per-form
  # DOM-id suffix, the placeholder, and the submit label differ, so those
  # are parameters. `with_extras` gates the host `form_extras` slot — it
  # renders only on the primary composer, not on replies (preserves the
  # pre-dedup reply behavior, which never rendered it).
  attr(:ctx, :map, required: true)
  attr(:editor_id, :string, required: true)
  attr(:suffix, :any, required: true)
  attr(:placeholder, :string, required: true)
  attr(:submit_label, :string, required: true)
  attr(:with_extras, :boolean, default: false)

  defp composer_form(assigns) do
    ~H"""
    <.form
      for={%{}}
      id={"comment-composer-#{@ctx.id}-#{@suffix}"}
      phx-submit="add_comment"
      phx-change="update_comment_draft"
      phx-target={@ctx.myself}
      class="space-y-1.5"
    >
      <%!-- A file pasted into the editor (a screenshot) is attached to
           the comment through the upload below, not written into its
           text (`PhoenixKitCommentsPasteFiles`). --%>
      <div
        id={"comment-paste-#{@ctx.id}-#{@suffix}"}
        phx-hook="PhoenixKitCommentsPasteFiles"
        phx-target={@ctx.myself}
        data-upload-name="attachment"
        data-attachments={to_string(@ctx.attachments_enabled?)}
        data-refuse="attachments_off"
        class="relative"
      >
        <%!-- Shown by the hook while a file is dragged over the composer. --%>
        <div
          data-drop-hint
          class="hidden pointer-events-none absolute inset-0 z-10 flex items-center justify-center rounded-lg border-2 border-dashed border-primary bg-base-100/80 text-sm font-medium text-primary"
        >
          {if @ctx.attachments_enabled?,
            do: gettext("Drop files to attach"),
            else: gettext("Attachments are disabled")}
        </div>
      <%= if @ctx.leaf_editor? do %>
        <.live_component
          module={Leaf}
          id={@editor_id}
          content={@ctx.new_comment || ""}
          mode={@ctx.editor_mode}
          notify={if @ctx.leaf_notify?, do: {__MODULE__, @ctx.id}}
          mentions={@ctx.leaf_notify? and @ctx.mentions_on}
          suggestions={
            if @ctx.leaf_notify? and @ctx.mentions_on, do: leaf_mention_suggestions(@ctx.mention_records), else: []
          }
          preset={:advanced}
          placeholder={@placeholder}
          height="auto"
          min_height="2.75rem"
          max_height="16rem"
          debounce={400}
          upload_handler={nil}
          sync_input_name="comment"
          loading_preset={:random}
          loading_text={nil}
          script_nonce={PhoenixKitComments.Web.CSP.nonce(:script) || ""}
          style_nonce={PhoenixKitComments.Web.CSP.nonce(:style)}
        />
        <p :if={@ctx.leaf_notify? and @ctx.mentions_on} class="text-xs opacity-50">
          {mention_hint(@ctx)}
        </p>
      <% else %>
        <textarea
          name="comment"
          placeholder={@placeholder}
          class="textarea textarea-sm w-full min-h-0 field-sizing-content max-h-64"
          rows="1"
          phx-debounce="150"
          phx-hook={@ctx.textarea_mentions && "MentionInput"}
          data-mention-target={@ctx.textarea_mentions == :component && @ctx.myself}
          id={"#{@ctx.id}-new-comment-#{@suffix}-#{@ctx[:draft_seq] || 0}"}
        ><%= @ctx.new_comment %></textarea>
        <p :if={@ctx.textarea_mentions} class="text-xs opacity-50">
          {mention_hint(@ctx)}
        </p>
      <% end %>
      </div>
      <.notice ctx={@ctx} place={:composer} />
      <%!-- The host's word on people mentioned who will not hear of it
           (`mention_warning`), while the draft is written. --%>
      <ul
        :if={mention_warnings(@ctx) != []}
        class="text-xs text-warning flex flex-col gap-0.5"
        data-mention-warnings
      >
        <li :for={warning <- mention_warnings(@ctx)} class="flex items-start gap-1">
          <.icon name="hero-exclamation-triangle" class="w-3.5 h-3.5 shrink-0 mt-px" />
          <span>{warning}</span>
        </li>
      </ul>

      <%!-- The count shows only near the limit (the last tenth) and past it. --%>
      <div
        :if={String.length(@ctx.new_comment) >= @ctx.max_length * 0.9}
        class={[
          "text-xs text-right",
          if(String.length(@ctx.new_comment) > @ctx.max_length,
            do: "text-error font-semibold",
            else: "text-base-content/60"
          )
        ]}
      >
        {String.length(@ctx.new_comment)} / {@ctx.max_length}
      </div>

      <%!-- Speaking for the project, not about it. Rendered only when the
            host supplied a verifier AND that verifier says this person
            qualifies right now — no control, no hint, for everyone else.
            The checked state is a suggestion; `resolve_attribution/2` asks
            again at submit and quietly downgrades a stale claim. It is
            rendered from what the person last chose (`:post_as_project`),
            or every re-render of this form would undo their click. --%>
      <label
        :if={@ctx.project_voice?}
        class="label cursor-pointer justify-start gap-2 py-1"
      >
        <input
          type="checkbox"
          name="post_as_project"
          class="checkbox checkbox-sm"
          checked={post_as_project?(@ctx)}
        />
        <span class="fieldset-legend text-sm">
          {gettext("Post as %{project}", project: @ctx.project_attribution[:label])}
        </span>
      </label>

      <%= if @with_extras and @ctx.form_extras != [], do: render_slot(@ctx.form_extras) %>

      <%!-- Persistent: recorder + live file input. Both must stay in the
           DOM across menu open/close so the upload state and the
           recording survive. The recorder shows nothing until the Record
           item starts it, then its timer, Send and Cancel; the clip it
           sends lands in the staged list below. --%>
      <%= if @ctx.attachments_enabled? do %>
        <.live_component
          module={AudioRecorder}
          id={recorder_id(@ctx, @suffix)}
          format={:native}
          max_seconds={voice_note_max_seconds()}
          label={nil}
          busy={false}
          errors={:notify}
          target={@ctx.myself}
          portal={false}
          start_button={false}
          upload={@ctx.uploads.attachment}
          class={nil}
          send_label={nil}
          send_icon="hero-paper-airplane"
          sending_label={nil}
        />
        <.live_file_input upload={@ctx.uploads.attachment} class="sr-only" />
      <% end %>

      <%!-- Staged media (uploads + selected GIF) --%>
      <%= if (@ctx.attachments_enabled? and (@ctx.uploads.attachment.entries != [] or @ctx.uploads.attachment.errors != [])) or @ctx.giphy_selected do %>
        <div class="space-y-2">
          <%= if @ctx.giphy_selected do %>
            <div class="flex items-center gap-3 bg-base-200 rounded p-2">
              <img
                src={@ctx.giphy_selected["preview_url"]}
                class="w-10 h-10 object-cover rounded shrink-0"
                alt=""
              />
              <div class="flex-1 min-w-0 text-sm font-medium truncate">{gettext("GIF")}</div>
              <button
                type="button"
                phx-click="remove_giphy"
                phx-target={@ctx.myself}
                class="btn btn-ghost btn-xs"
                aria-label={gettext("Remove GIF")}
              >
                <.icon name="hero-x-mark" class="w-4 h-4" />
              </button>
            </div>
          <% end %>

          <%= for entry <- @ctx.uploads.attachment.entries do %>
            <div class="flex items-center gap-3 bg-base-200 rounded p-2">
              <.icon
                name={attachment_icon(entry.client_type)}
                class="w-5 h-5 shrink-0 text-base-content/60"
              />
              <div class="flex-1 min-w-0">
                <div class="text-sm font-medium truncate">{entry.client_name}</div>
                <%= if entry.progress > 0 and entry.progress < 100 do %>
                  <progress
                    class="progress progress-primary w-full h-1"
                    value={entry.progress}
                    max="100"
                  ></progress>
                <% end %>
              </div>
              <button
                type="button"
                phx-click="cancel_upload"
                phx-value-ref={entry.ref}
                phx-target={@ctx.myself}
                aria-label={gettext("Remove %{name}", name: entry.client_name)}
                class="btn btn-ghost btn-xs"
              >
                <.icon name="hero-x-mark" class="w-4 h-4" />
              </button>
            </div>
          <% end %>

          <%= for err <- upload_errors(@ctx.uploads.attachment) do %>
            <p class="text-xs text-error">{upload_error_label(err)}</p>
          <% end %>
          <%= for entry <- @ctx.uploads.attachment.entries, err <- upload_errors(@ctx.uploads.attachment, entry) do %>
            <p class="text-xs text-error">
              {entry.client_name}: {upload_error_label(err)}
            </p>
          <% end %>
        </div>
      <% end %>

      <div class="flex flex-wrap items-center justify-between gap-2">
        <div class="flex items-center gap-2">
          <%= if @ctx.attachments_enabled? or @ctx.giphy_enabled? do %>
              <div class="relative inline-block">
                <button
                  type="button"
                  phx-click="toggle_attach_menu"
                  phx-target={@ctx.myself}
                  aria-haspopup="menu"
                  aria-expanded={to_string(@ctx.attach_menu_open?)}
                  aria-label={gettext("Attach media")}
                  title={gettext("Attach media")}
                  class={[
                    "btn btn-xs btn-square",
                    if(@ctx.attach_menu_open?, do: "btn-primary", else: "btn-ghost")
                  ]}
                >
                  <.icon name="hero-paper-clip" class="w-4 h-4" />
                </button>

                <%= if @ctx.attach_menu_open? do %>
                  <ul
                    phx-click-away="close_attach_menu"
                    phx-window-keydown="close_attach_menu"
                    phx-key="escape"
                    phx-target={@ctx.myself}
                    role="menu"
                    aria-label={gettext("Attach media options")}
                    class="absolute top-full left-0 mt-1 z-50 menu menu-sm bg-base-100 rounded-box shadow-lg border border-base-300 w-48 p-1"
                  >
                    <%= if @ctx.giphy_enabled? do %>
                      <li role="none">
                        <button
                          type="button"
                          role="menuitem"
                          phx-click="open_giphy_from_menu"
                          phx-target={@ctx.myself}
                          class="flex items-center gap-2"
                        >
                          <.icon name="hero-film" class="w-4 h-4" /> {gettext("GIF")}
                        </button>
                      </li>
                    <% end %>

                    <%= if @ctx.attachments_enabled? do %>
                      <li role="none">
                        <label
                          for={@ctx.uploads.attachment.ref}
                          role="menuitem"
                          phx-click="close_attach_menu"
                          phx-target={@ctx.myself}
                          class="flex items-center gap-2 cursor-pointer"
                          title={
                            ngettext(
                              "Up to %{count} file, max %{size} MB",
                              "Up to %{count} files, max %{size} MB each",
                              @ctx.max_attachments,
                              count: @ctx.max_attachments,
                              size: @ctx.max_attachment_size_mb
                            )
                          }
                        >
                          <.icon name="hero-paper-clip" class="w-4 h-4" /> {gettext("Upload a file")}
                        </label>
                      </li>

                      <li role="none">
                        <button
                          type="button"
                          role="menuitem"
                          phx-click={
                            start_recording(@ctx, @suffix)
                            |> JS.push("close_attach_menu", target: @ctx.myself)
                          }
                          class="flex items-center gap-2"
                        >
                          <.icon name="hero-microphone" class="w-4 h-4" /> {gettext("Record audio")}
                        </button>
                      </li>
                    <% end %>
                  </ul>
                <% end %>

                <%= if @ctx.giphy_open? do %>
                  <div
                    class="pk-giphy-backdrop"
                    phx-click="close_giphy_picker"
                    phx-target={@ctx.myself}
                  >
                    <div
                      phx-click="noop"
                      phx-target={@ctx.myself}
                      phx-window-keydown="close_giphy_picker"
                      phx-key="escape"
                      role="dialog"
                      aria-modal="true"
                      aria-label={gettext("Giphy picker")}
                      class="pk-giphy-picker p-3 shadow-lg bg-base-100 rounded-box border border-base-300"
                    >
                      <label for={"giphy-search-#{@ctx.id}-#{@suffix}"} class="sr-only">
                        {gettext("Search GIFs")}
                      </label>
                      <input
                        id={"giphy-search-#{@ctx.id}-#{@suffix}"}
                        type="text"
                        name="q"
                        value={@ctx.giphy_query}
                        placeholder={gettext("Search GIFs...")}
                        aria-label={gettext("Search GIFs")}
                        class="input input-sm w-full"
                        phx-keyup="giphy_search"
                        phx-target={@ctx.myself}
                        phx-debounce="300"
                        data-pkc-no-enter
                        autocomplete="off"
                      />

                      <div class="pk-giphy-picker-scroll mt-2">
                        <%= cond do %>
                          <% @ctx.giphy_results != [] -> %>
                            <div
                              class="grid gap-2"
                              role="listbox"
                              aria-label={gettext("GIF results")}
                              style="grid-template-columns: repeat(3, minmax(0, 1fr));"
                            >
                              <%= for gif <- @ctx.giphy_results do %>
                                <button
                                  type="button"
                                  role="option"
                                  aria-label={gettext("Select GIF %{id}", id: gif["id"])}
                                  phx-click="select_giphy"
                                  phx-value-id={gif["id"]}
                                  phx-target={@ctx.myself}
                                  class="border border-base-300 rounded hover:border-primary overflow-hidden bg-base-200"
                                >
                                  <img
                                    src={gif["preview_url"]}
                                    loading="lazy"
                                    alt=""
                                    class="w-full object-cover"
                                    style="height: 6rem;"
                                  />
                                </button>
                              <% end %>
                            </div>
                          <% String.trim(@ctx.giphy_query) == "" -> %>
                            <p class="text-xs text-base-content/60 text-center py-4">
                              {gettext("Type a search term to find GIFs.")}
                            </p>
                          <% true -> %>
                            <p class="text-xs text-base-content/60 text-center py-4">
                              {gettext("No results.")}
                            </p>
                        <% end %>
                      </div>
                    </div>
                  </div>
                <% end %>
              </div>
          <% end %>
        </div>

        <div class="flex items-center gap-2">
          <%!-- The always-open box (`composer_start_open`, at the primary  --%>
          <%!-- position) cannot be dismissed. One opened by a click at the  --%>
          <%!-- other position of `:both` can: Cancel hands the editor back  --%>
          <%!-- to the primary box.                                          --%>
          <button
            :if={not always_open_box?(@ctx, @suffix)}
            type="button"
            phx-click="cancel_new_comment"
            phx-target={@ctx.myself}
            class="btn btn-ghost btn-xs"
          >
            {gettext("Cancel")}
          </button>
          <%!-- Without this a double-click on a slow link posted the same
               comment twice: two events queue, both carry the same text,
               attachments are consumed by the first and the second lands as
               a text-only twin. --%>
          <button
            type="submit"
            phx-disable-with={gettext("Posting…")}
            class="btn btn-primary btn-xs gap-1"
          >
            <.icon name="hero-paper-airplane" class="w-3.5 h-3.5" /> {@submit_label}
          </button>
        </div>
      </div>
    </.form>
    """
  end

  # The "Write comment" composer for one placement (:top or :bottom).
  # Renders the open form when this position is the one currently open
  # (`composer_open_at == position`) and no reply is in progress; the
  # "Write comment" button when closed; the sign-in notice (once, at the
  # primary position) when the viewer can't post. Driven entirely by the
  # parent's assigns, passed through as `ctx`, so events target the
  # parent LiveComponent (`ctx.myself`).
  attr(:ctx, :map, required: true)
  attr(:position, :atom, required: true)

  defp new_comment_composer(assigns) do
    # Top composer sits above the list (mb), bottom sits below it (mt).
    assigns =
      assign(assigns, :spacing, if(assigns.position == :top, do: "mb-2", else: "mt-2"))

    ~H"""
    <%= cond do %>
      <% not @ctx.can_post? -> %>
        <%= if @position == primary_composer_position(@ctx.composer_position) do %>
          <div class={[@spacing, "text-sm text-base-content/60"]}>
            {gettext("Sign in to post a comment.")}
          </div>
        <% end %>
      <% composer_open_here?(@ctx, @position) and is_nil(@ctx.reply_to) -> %>
        <div class={@spacing}>
          <.composer_form
            ctx={@ctx}
            editor_id={draft_editor_id(@ctx.id, @position)}
            suffix={@position}
            placeholder={gettext("Write a comment...")}
            submit_label={gettext("Post Comment")}
            with_extras
          />
        </div>
      <% is_nil(@ctx.reply_to) -> %>
        <div class={@spacing}>
          <button
            type="button"
            phx-click="open_composer"
            phx-value-position={@position}
            phx-target={@ctx.myself}
            class="w-full flex items-center gap-2 rounded-field border border-base-300 bg-base-100 px-3 py-2 text-left text-sm text-base-content/50 hover:border-base-content/30 cursor-text"
          >
            <.icon name="hero-chat-bubble-left" class="w-4 h-4 shrink-0" />
            <span class="truncate">{gettext("Write comment")}</span>
          </button>
        </div>
      <% true -> %>
    <% end %>
    """
  end

  # Open at this position: the one the reader opened, or — with
  # `composer_start_open` and nothing opened — the main one.
  defp composer_open_here?(ctx, position) do
    ctx.composer_open_at == position or
      (is_nil(ctx.composer_open_at) and ctx[:composer_start_open] == true and
         position == primary_composer_position(ctx.composer_position))
  end

  # The top-level box `composer_start_open` keeps open: the primary position,
  # not a reply (whose suffix is the parent's uuid) and not the other box of
  # `:both`, which a reader opened by a click.
  defp always_open_box?(ctx, suffix) do
    ctx[:composer_start_open] == true and is_nil(ctx[:reply_to]) and
      suffix == primary_composer_position(ctx.composer_position)
  end

  # The single position that shows the "sign in to post" notice when the
  # viewer can't post — avoids rendering it twice for composer_position
  # :both. First present position wins.
  defp primary_composer_position(:bottom), do: :bottom
  defp primary_composer_position(_), do: :top

  defp project_voice_offered?(ctx) do
    case {ctx[:project_attribution], ctx[:current_user]} do
      {%{} = attribution, %{} = user} -> eligible_for_project_voice?(attribution, user)
      _ -> false
    end
  end

  # What gets frozen onto the row. The checkbox is INTENT; this is the
  # decision, made server-side at submit.
  #
  # Re-asking the host's `verify` at write is the point: the composer was
  # rendered at some earlier moment, and membership can be revoked in
  # between. Trusting the assign would mean a removed member could keep
  # speaking for the project by leaving a tab open.
  #
  # A refused claim quietly becomes a personal comment rather than an
  # error — the comment is still perfectly valid, and an error here would
  # also make the control a membership oracle.
  defp resolve_attribution(socket, params) do
    user = socket.assigns.current_user
    personal = %{mode: "personal", label: display_name(user)}

    with true <- params["post_as_project"] in ["true", "on", true],
         %{} = attribution <- socket.assigns[:project_attribution],
         true <- eligible_for_project_voice?(attribution, user) do
      %{
        mode: "project",
        label: attribution[:label],
        project_uuid: attribution[:project_uuid]
      }
    else
      _ -> personal
    end
  end

  defp eligible_for_project_voice?(%{verify: verify} = attribution, user)
       when is_function(verify, 1) do
    is_binary(attribution[:label]) and attribution[:label] != "" and
      safe_verify(verify, user.uuid) == true
  end

  # No verifier supplied means the host cannot vouch for anyone, so nobody
  # speaks for the project. Fail closed.
  defp eligible_for_project_voice?(_attribution, _user), do: false

  # The host's function, which may query its database. A raise or an exit
  # in it is a "no", like every other host callback here: let through, it
  # took the host LiveView down from inside this component, with the draft
  # and the staged files. Only the kind of failure is logged; the message
  # may quote the host's data.
  defp safe_verify(verify, user_uuid) do
    verify.(user_uuid)
  rescue
    error ->
      Logger.warning(
        "[Comments] project_attribution verify raised #{inspect(error.__struct__)}; " <>
          "not offering the project voice"
      )

      false
  catch
    kind, _reason ->
      Logger.warning(
        "[Comments] project_attribution verify failed (#{kind}); not offering the project voice"
      )

      false
  end

  # The box as the person left it, or the host's default until they touch it.
  defp post_as_project?(ctx) do
    case ctx[:post_as_project] do
      choice when is_boolean(choice) -> choice
      _ -> ctx.project_attribution[:default_on] == true
    end
  end

  # Recorded only while the box is on the page: without it a missing
  # parameter means "no box", not "unticked".
  defp put_post_as_project(socket, params) do
    if socket.assigns[:project_voice?] do
      assign(socket, :post_as_project, params["post_as_project"] in ["true", "on"])
    else
      socket
    end
  end

  # A reply is one level below its parent, and `create_comment/4` refuses a
  # depth at or past the limit.
  defp reply_fits?(%{depth: depth}, max_depth) when is_integer(depth) and is_integer(max_depth),
    do: depth + 1 < max_depth

  defp reply_fits?(_comment, _max_depth), do: true

  # Who a comment is FROM, for the header.
  #
  # `author_display_name` is FROZEN on the row at write time. Re-deriving it
  # would rewrite history: a person who leaves, is renamed, or later fills in
  # a profile would have every comment they ever made silently re-signed —
  # and someone who posted under a project's name would be un-masked by an
  # unrelated membership change. Older rows have no frozen value, so they
  # fall back to the live chain.
  #
  # Never `user.email`, which is what this used to print, on public boards
  # included.
  #
  # Public because the moderation page shows the same name to a moderator
  # who may not see the author's email.
  @doc false
  @spec author_name(map()) :: String.t()
  def author_name(%{author_display_name: name}) when is_binary(name) and name != "", do: name
  def author_name(%{user: %User{} = user}), do: display_name(user)
  def author_name(_), do: gettext("Unknown")

  # Core's chain: name, then username, then the LOCAL PART of the email —
  # never the address itself.
  defp display_name(user), do: User.display_name(user)

  # ── The person behind an organization's comment ──────────────────

  @acting_modes [:organization, :person, :both]

  # The `acting_person` attr as a comment reads it: a mode, or the host's
  # function with the viewer's scope it is asked with.
  defp acting_view(%{acting_person: fun} = assigns) when is_function(fun, 2),
    do: {fun, assigns[:pk_scope]}

  defp acting_view(%{acting_person: mode}) when mode in @acting_modes, do: mode
  defp acting_view(_assigns), do: :organization

  # What this comment's header shows. Only a comment with a recorded person
  # has a choice. One posted as a project has none either: the project's
  # name is there so a reader does not see who wrote.
  defp acting_mode(%{attribution_mode: "project"}, _view), do: :organization

  defp acting_mode(comment, view) do
    if Comment.acting_person_name(comment),
      do: chosen_acting_mode(comment, view),
      else: :organization
  end

  defp chosen_acting_mode(_comment, mode) when mode in @acting_modes, do: mode

  # The host's function runs inside the render: a raise or an exit there
  # would take the page down with the thread. Anything that is not a mode
  # shows the organization — the least a reader can be shown.
  defp chosen_acting_mode(comment, {fun, scope}) when is_function(fun, 2) do
    case fun.(comment, scope) do
      mode when mode in @acting_modes -> mode
      _ -> :organization
    end
  rescue
    _ -> :organization
  catch
    _kind, _reason -> :organization
  end

  defp chosen_acting_mode(_comment, _view), do: :organization

  # The header's name. "Unknown" for a comment whose account is gone, as
  # before — except where the header names the person, who is still known.
  defp header_name(comment, :person), do: Comment.acting_person_name(comment)

  defp header_name(comment, :both),
    do:
      author_via_person(header_name(comment, :organization), Comment.acting_person_name(comment))

  defp header_name(%{user: nil}, :organization), do: gettext("Unknown")
  defp header_name(comment, :organization), do: author_name(comment)

  # "Organization · via Person", in core's Activity page's words. One
  # sentence, so a locale can order and inflect it. Public because the
  # moderation page prints the same line.
  @doc false
  @spec author_via_person(String.t(), String.t()) :: String.t()
  def author_via_person(organization, person),
    do: gettext("%{organization} · via %{person}", organization: organization, person: person)

  defp leaf_available?, do: Code.ensure_loaded?(Leaf)

  # Effective editor choice: rich text only when the host wants it AND Leaf
  # is loaded — every composer/edit/submit path keys off `:leaf_editor?`.
  # `:leaf_notify?`: that Leaf talks to this component directly (see
  # `leaf_notify?/0`), which the `@` / `#` popup in the rich editor needs.
  defp assign_editor_flags(socket) do
    leaf_editor? = socket.assigns.rich_text and leaf_available?()

    socket
    |> assign(:leaf_editor?, leaf_editor?)
    |> assign(:leaf_notify?, leaf_editor? and leaf_notify?())
  end

  @doc false
  # Whether the installed Leaf can send its messages to this component
  # (`notify`, Leaf 0.11). Read from Leaf's own attribute declarations
  # rather than its version, so an unreleased checkout with the feature
  # counts. Without it Leaf reports to the host LiveView as before
  # (`forward_leaf_event/2`), and the rich editor offers no mentions — the
  # popup's question would have nowhere to go.
  #
  # `config :phoenix_kit_comments, :leaf_notify, true | false` overrides the
  # detection (the tests use it to exercise both sides with one Leaf).
  @spec leaf_notify?() :: boolean()
  def leaf_notify? do
    case Application.get_env(:phoenix_kit_comments, :leaf_notify, :auto) do
      value when is_boolean(value) -> value
      _ -> leaf_available?() and detect_leaf_notify()
    end
  end

  defp detect_leaf_notify do
    with true <- function_exported?(Leaf, :__components__, 0),
         %{attrs: attrs} <- Map.get(Leaf.__components__(), :leaf_editor) do
      Enum.any?(attrs, &(&1.name == :notify))
    else
      _ -> false
    end
  rescue
    _ -> false
  end

  # Site-wide default editor mode for every Leaf instance we render.
  # Leaf's `:mode` clauses have no catch-all, so a string setting
  # value or anything unrecognised is normalised here rather than blowing
  # up inside Leaf's update/2. Settings reads can also raise when no repo
  # is configured, same as `PhoenixKitComments.enabled?/0` — hence the
  # rescue.
  defp default_editor_mode do
    __normalize_editor_mode__(PhoenixKit.Settings.get_editor_mode())
  rescue
    _ -> @default_editor_mode
  end

  @doc false
  # Public only so the mode contract can be pinned by a unit test.
  @spec __normalize_editor_mode__(term()) :: atom()
  def __normalize_editor_mode__(mode) when mode in @leaf_editor_modes, do: mode

  def __normalize_editor_mode__(mode) when is_binary(mode) do
    Enum.find(@leaf_editor_modes, @default_editor_mode, &(to_string(&1) == mode))
  end

  def __normalize_editor_mode__(_mode), do: @default_editor_mode

  # The Leaf editor of the box the comment was written in: the main box at
  # its position, or a reply's (which closes anyway, but is cleared all the
  # same so a re-opened reply never shows the old text).
  defp clear_draft_editor(%{assigns: %{leaf_editor?: true} = assigns}) do
    editor_id =
      case assigns[:reply_to] do
        uuid when is_binary(uuid) ->
          reply_editor_id(assigns.id, uuid)

        _ ->
          position =
            assigns[:composer_open_at] || primary_composer_position(assigns.composer_position)

          draft_editor_id(assigns.id, position)
      end

    send_update(Leaf, id: editor_id, action: :set_content, content: "")
  end

  defp clear_draft_editor(_socket), do: :ok

  # Draft editor id is position-scoped (:top / :bottom) so a
  # composer_position: :both embed never mounts two Leaf editors under
  # the same DOM id. Only one position is open at a time, but the ids
  # still differ so morphdom can't confuse them.
  defp draft_editor_id(component_id, position),
    do: "pk-comments:#{component_id}:draft:#{position}"

  defp reply_editor_id(component_id, comment_uuid),
    do: "pk-comments:#{component_id}:reply:#{comment_uuid}"

  defp edit_editor_id(component_id, comment_uuid),
    do: "pk-comments:#{component_id}:edit:#{comment_uuid}"
end
