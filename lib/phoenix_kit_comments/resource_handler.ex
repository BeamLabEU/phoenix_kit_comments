defmodule PhoenixKitComments.ResourceHandler do
  @moduledoc """
  The contract a module implements to hook into comments.

  One handler per `resource_type`. A PhoenixKit module names its own from
  `resource_links/0`, which needs no host configuration:

      def resource_links, do: %{"post" => MyModule.Posts}

  A host overrides that, or registers a type no PhoenixKit module owns, in
  config — the config entry wins for its type:

      config :phoenix_kit, :comment_resource_handlers, %{
        "post" => MyApp.Posts
      }

  Both land in core's `PhoenixKit.ResourceLinks.handlers/0`, the one registry
  this package dispatches from. A `resource_links/0` entry that is a path
  template rather than a module makes the record clickable but is not a
  handler: it receives no events.

  Every callback is optional — implement only the events you care about — so
  a handler is free to be a two-line module that reacts to one thing.

  ## Why adopt the behaviour

  Dispatch is by `function_exported?/3`, and it always will be: a handler is
  named by a module or in host config, may live in another application, and
  may legitimately implement none of these. That is a good property, and it
  has one bad consequence — a callback this package never finds is indistinguishable from
  one you chose not to write. Misname `on_comment_create` (no `d`), take two
  arguments instead of three, and nothing happens: no error, no warning, no
  notification, and nothing to grep for. The host discovers it when someone
  reports that notifications stopped.

  `@behaviour PhoenixKitComments.ResourceHandler` turns that into a compile
  warning at the point of the mistake. It is not required and changes nothing
  at runtime; it only makes the failure loud. Handlers registered today keep
  working untouched.

      defmodule MyApp.Posts do
        @behaviour PhoenixKitComments.ResourceHandler

        @impl true
        def on_comment_created(_type, post_uuid, comment) do
          MyApp.Posts.notify_author(post_uuid, comment)
        end
      end

  ## What is passed

  The event callbacks all receive the `resource_type` and `resource_uuid` the
  comment was filed against, so one handler can serve several types.

  Reaction callbacks take a map rather than the comment alone because the
  comment row carries its *author*, not the person reacting — `:liker_uuid`
  is the only place that appears.

  A comment written by a person acting for an organization has the
  organization's account in `user_uuid` and the person in `acting_user_uuid`,
  with their name as it read then in `acting_display_name` (both `nil`
  otherwise): a "new comment" email can name the person.

  ## Paths are RAW

  `resolve_comment_resources/1` returns `path` WITHOUT the PhoenixKit url
  prefix — the renderer applies `Routes.path/1` once. A handler that
  pre-prefixes gets a doubled prefix.

  ## What is NOT decided here

  Reaction callbacks fire only when the state actually changed
  (`{:ok, :liked}`), never on an `:already_liked` no-op. Self-action skipping
  — not notifying someone who liked their own comment — is left to the
  handler, which is the only party that knows whether that matters.

  A callback that raises is caught and logged; it cannot fail the comment
  that triggered it.
  """

  alias PhoenixKitComments.Comment

  @typedoc "The host's own type key for a commentable record, e.g. `\"order\"`."
  @type resource_type :: String.t()

  @typedoc "The record's uuid."
  @type resource_uuid :: Ecto.UUID.t()

  @typedoc """
  A reaction event. The comment plus who reacted — the row itself only knows
  its author.
  """
  @type reaction :: %{comment: Comment.t(), liker_uuid: Ecto.UUID.t()}

  @doc """
  Titles and RAW deep-links for the given uuids.

  Returns `%{uuid => %{title: String.t(), path: String.t()}}`. May also
  carry `:full_title` (tooltip), `:thumb_url` (chip thumbnail) and
  `:thumb_style` (the thumbnail's placement in its round frame: an inline
  style for an absolutely positioned `<img>`, e.g. a person's stored avatar
  crop; absent means cover); a uuid the handler does not recognise is
  simply absent from the map.
  """
  @callback resolve_comment_resources([resource_uuid()]) :: %{
              optional(resource_uuid()) => map()
            }

  @doc """
  Which of this type's records the viewer may moderate comments on.

  Answers `:all` (every record of the type) or the list of resource uuids
  (strings). Not implemented, an empty list, anything else, a raise or an
  exit all mean NONE: the moderation page fails closed, so a type whose
  handler does not answer is invisible to a holder of the base `comments`
  key (a `comments.moderate_all` holder sees every comment and this is not
  asked). Called with the viewer's `PhoenixKit.Users.Auth.Scope`, once per
  resource type, each time:

    * the moderation page builds its list, and on every moderation action;
    * an embedded thread updates (`CommentsComponent` decides whether the
      viewer moderates the record it shows), and on every edit or delete
      there;
    * the media library checks whether a file a comment shows may be
      trashed (`PhoenixKitComments.RemovalGuard`), when one is attached.

  Start from what the viewer can reach (their projects, their records),
  never from every commented record, and keep the answer small. The list is
  bound as one array parameter, so its length is not capped by the
  database's parameter limit, but it is held in memory on every page load.
  """
  @callback moderatable_resources(resource_type(), scope :: term()) :: :all | [String.t()]

  @doc """
  Who can be mentioned in this record's thread: `:all` (everyone core's
  search offers, as without this callback) or a list of user uuids. Then those
  people can, whatever their roles, and nobody else: core's own rule, that an
  account must reach the admin area, applies to `:all` only. An account that is
  deactivated, unconfirmed or for the API alone is left out for you. For a thread whose readers must not learn who else uses the
  site.

  Asked with the thread and the scope of the person it is about:

    * the WRITER, when they type `@` and again when a comment is published or
      edited, before anyone is notified. A mention typed by hand is a mention
      like any other, so someone off the list is never notified, whatever the
      text says;
    * the READER, once per load of a thread that mentions someone. A person off
      the list is shown as the text the writer typed: no name is looked up, no
      picture, no link.

  `scope` is a `PhoenixKit.Users.Auth.Scope`, or `nil` for a visitor who is
  not signed in. When a comment is approved later, it is the author's scope
  read from the database: with every role they hold (which one they wrote
  under is not known), without the person who was acting for an organization.

  The writer needs no leaving out: they are not offered themselves and not
  notified by their own words, nor is the person writing for an organization.

  A notification carries the comment's text only when `visible_resource_uuids/2`
  of this handler (`PhoenixKit.Mentions`) says its reader may see the record;
  without that callback it is the line and the link.

  A raise, an exit or any other answer means nobody. Keep it quick, it is asked
  for every letter typed after `@`.

      def mentionable(%{resource_type: "order", resource_uuid: uuid, scope: _scope}),
        do: MyApp.Orders.participant_uuids(uuid)
  """
  @callback mentionable(%{
              resource_type: resource_type(),
              resource_uuid: resource_uuid(),
              scope: term()
            }) :: :all | [Ecto.UUID.t()]

  @doc "A comment was created. Check `comment.parent_uuid` to tell a reply apart."
  @callback on_comment_created(resource_type(), resource_uuid(), Comment.t()) :: any()

  @doc """
  A comment that had never been published became visible for the first time,
  through approval, restoration, or a server-side status update. A comment
  published at creation is announced by `on_comment_created/3`.

  Fires once per comment, never again: restoring a deleted comment that was
  published before, or approving one again after it was hidden, fires no
  callback at all. So the callbacks cannot carry a running tally (created
  minus deleted drifts down with every restore); a host that shows a count
  asks `PhoenixKitComments.count_comments/3` instead.
  """
  @callback on_comment_published(resource_type(), resource_uuid(), Comment.t()) :: any()

  @doc """
  A comment was soft-deleted. Restoring it later fires nothing (see
  `on_comment_published/3`).
  """
  @callback on_comment_deleted(resource_type(), resource_uuid(), Comment.t()) :: any()

  @doc "Someone liked a comment. Fires only on an actual change of state."
  @callback on_comment_liked(resource_type(), resource_uuid(), reaction()) :: any()

  @doc "Someone withdrew a like."
  @callback on_comment_unliked(resource_type(), resource_uuid(), reaction()) :: any()

  @doc "Someone disliked a comment."
  @callback on_comment_disliked(resource_type(), resource_uuid(), reaction()) :: any()

  @doc "Someone withdrew a dislike."
  @callback on_comment_undisliked(resource_type(), resource_uuid(), reaction()) :: any()

  @optional_callbacks resolve_comment_resources: 1,
                      moderatable_resources: 2,
                      mentionable: 1,
                      on_comment_created: 3,
                      on_comment_published: 3,
                      on_comment_deleted: 3,
                      on_comment_liked: 3,
                      on_comment_unliked: 3,
                      on_comment_disliked: 3,
                      on_comment_undisliked: 3

  @doc """
  The callbacks this package dispatches, as `{name, arity}`.

  Exposed so the dispatcher and the contract can be checked against each
  other — a callback added to one and not the other is exactly the silent
  mismatch this module exists to prevent.
  """
  @spec callbacks() :: [{atom(), arity()}]
  def callbacks, do: __MODULE__.behaviour_info(:callbacks) |> Enum.sort()

  @doc """
  The lookup callbacks: questions a caller asks a handler by name and reads
  the answer of, rather than events fired at it.

  `resolve_comment_resources/1` is asked by core's `PhoenixKit.ResourceLinks`
  (titles and links); `moderatable_resources/2` by this package's
  moderation scope (`PhoenixKitComments.moderation_scope/1`); `mentionable/1`
  by `PhoenixKitComments.mentionable/3`. None goes through the event dispatcher, so checks over "the events" exclude them
  rather than assume the contract is uniform.
  """
  @spec lookup_callbacks() :: [{atom(), arity()}]
  def lookup_callbacks,
    do: [mentionable: 1, moderatable_resources: 2, resolve_comment_resources: 1]

  @doc """
  The comment-event callbacks, i.e. everything except the lookups
  (`lookup_callbacks/0`).

  These are the ones the dispatcher fires by name with three arguments.
  """
  @spec event_callbacks() :: [{atom(), arity()}]
  def event_callbacks, do: callbacks() -- lookup_callbacks()
end
