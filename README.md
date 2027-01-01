# PhoenixKitComments

[![Elixir](https://img.shields.io/badge/Elixir-~%3E_1.18-4B275F)](https://elixir-lang.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Resource-agnostic, polymorphic commenting module for [PhoenixKit](https://github.com/BeamLabEU/phoenix_kit). Drop-in comments with nested replies, like/dislike reactions, attachments, voice notes, Giphy, moderation, and an admin dashboard.

## Features

- **Polymorphic comments** — attach comments to any resource via `(resource_type, resource_uuid)` with zero schema coupling
- **Nested replies** — self-referencing `parent_uuid` with automatic depth tracking, up to `comments_max_depth` (default 10)
- **Like/dislike reactions** — one per user per comment, with denormalized counters and transaction-safe updates
- **Attachments and voice notes** — images, video, audio and files, pasted, dropped or picked, through the host's storage
- **Translated** — English, German, Spanish, Estonian, French, Italian, Russian, Ukrainian and Chinese
- **Organizations** — a comment written by a person acting for an organization keeps the organization as its author and records the person; the host decides which of the two each reader sees
- **Moderation** — optional approval workflow; comments start as `"pending"` when moderation is enabled
- **Admin dashboard** — search, filter by status/resource type, paginate, and perform bulk actions
- **Auto-discovery** — implements `PhoenixKit.Module` behaviour; PhoenixKit finds it at startup with zero config
- **LiveView component** — embeddable `CommentsComponent` for any page

## Installation

This module requires PhoenixKit `>= 3.15.0 and < 4.0.0`. Add
`phoenix_kit_comments` to your dependencies in `mix.exs`.

```elixir
def deps do
  [
    {:phoenix_kit_comments, "~> 0.10"}
  ]
end
```

Fetch dependencies and create the tables.

```bash
mix deps.get
mix phoenix_kit.update
```

**Upgrading from 0.9 or earlier** — update any older version requirements in
`mix.exs`, then run the following in the host app.

```bash
mix deps.update phoenix_kit leaf phoenix_kit_comments
mix phoenix_kit.update
```

`mix phoenix_kit.update` runs core's migrations and generates a wrapper for
`PhoenixKitComments.Migrations`. Commit that migration and apply it in each
environment before serving requests with 0.10. Migration V2 adds the nullable
`acting_user_uuid` and `acting_display_name` columns. Existing comments keep
their original attribution.

PhoenixKit auto-discovers the module at startup — no router or config entry needed.

## Quick Start

1. Add the dependency to `mix.exs`
2. Run `mix deps.get` and `mix phoenix_kit.update`
3. Enable the module on the admin Modules page (the `comments_enabled` setting)
4. Embed the `CommentsComponent` in your LiveViews
5. For rich text (the default), [register Leaf's JavaScript hooks](#javascript-wiring)

## Usage

### Embedding comments on a page

Use the `CommentsComponent` LiveComponent in any LiveView:

```heex
<.live_component
  module={PhoenixKitComments.Web.CommentsComponent}
  id="comments"
  resource_type="post"
  resource_uuid={@post.uuid}
  current_user={@current_user}
/>
```

### Organizations: the person behind a comment

In a session where a person acts for a managed organization, the session's user
is the organization's account and the person is `Scope.acting_user_uuid(scope)`.
A comment written there keeps the organization as its author (`user_uuid`,
`author_display_name`), so who may edit or delete it, your handler's callbacks
and every count work as before. It also records the person:

- `acting_user_uuid` — the person (`nil` once that person is deleted);
- `acting_display_name` — their name as it read when they wrote. It stays when
  they are renamed or deleted.

Both are on every `%Comment{}` you are handed (`get_comment/1`,
`list_comments/3`, the handler callbacks), and the moderation page prints
"Organization · via Person". The `comments.comment_created`, `_updated` and
`_deleted` activity entries carry `acting_user_uuid` (and `impersonated_by_uuid`
when you pass `pk_scope`), so core's Activity page names the person too.

The component reads the person at submit from `pk_scope` when it belongs to
`current_user`, otherwise from `current_user`. Only server code can set the
person. Comment avatars use the saved name for initials. As with mentions,
only viewers with `users` access receive Gravatar URLs containing email hashes.

What a reader sees is yours to decide, with `acting_person`:

```heex
<.live_component
  module={PhoenixKitComments.Web.CommentsComponent}
  id="comments"
  resource_type="order"
  resource_uuid={@order.uuid}
  current_user={@scope.user}
  pk_scope={@scope}
  acting_person={fn _comment, scope -> if MyApp.staff?(scope), do: :both, else: :person end}
/>
```

| Value | The header shows |
|-------|------------------|
| `:organization` (default) | the organization's name, as before |
| `:person` | the person's name and face |
| `:both` | "Organization · via Person" |
| `fn comment, scope -> mode end` | your choice per comment and viewer (`scope` is the viewer's, `nil` when anonymous) |

A comment with no recorded person (one written in a person's own session, and
every comment from before 0.10.0) shows as it always did, whatever the mode. So
does a comment posted as a project (`project_attribution`): the project's name
is there so readers do not see who wrote.

From your own code, pass the person to `create_comment/4` as `:acting_user`
(an atom key; string keys from params are ignored):

```elixir
PhoenixKitComments.create_comment("order", order.uuid, scope.user.uuid, %{
  content: "Shipped today.",
  acting_user: Scope.acting_user_uuid(scope)
})
```

### Resource handler callbacks

A module whose records are commented on names a handler per `resource_type`, to
make those records clickable in the moderation admin and to receive lifecycle
notifications. A PhoenixKit module does it from its own `PhoenixKit.Module`,
with no host configuration:

```elixir
# in the module that owns the "ticket" records
def resource_links, do: %{"ticket" => MyModule.Tickets}

# or, a link only (no handler, no notifications): a path template
def resource_links, do: %{"widget" => "/admin/widgets/:uuid"}
```

A template declared here is an internal route: give it raw, with no URL prefix,
and the prefix and locale are applied when it renders. The Settings template
below is for host pages and is used as written.

A host app overrides a module's handler, or registers one of its own types, in
config — the config entry wins for its type:

```elixir
# config/config.exs
config :phoenix_kit, :comment_resource_handlers, %{
  "order" => MyApp.Orders
}
```

A link is resolved per type in this order, stopping at the first that answers:
the handler's `resolve_comment_resources/1`, then a `resource_links/0` path
template, then the template under Settings → Comments → Resource Paths (the
no-code option for a host page, rendered as a plain link).

Handler modules can implement:

- `on_comment_created/3` — called after a comment is created
- `on_comment_published/3` — called when a previously unpublished comment first becomes visible after creation
- `on_comment_deleted/3` — called after a comment is deleted. Restoring it
  fires nothing, so these callbacks cannot keep a running count; call
  `PhoenixKitComments.count_comments/3` for one
- `on_comment_liked/3`, `on_comment_unliked/3`, `on_comment_disliked/3`,
  `on_comment_undisliked/3` — called when a reaction actually changes, never on
  an "already reacted" no-op
- `resolve_comment_resources/1` — returns `%{uuid => %{title: ..., path: ...}}` for
  admin display, with optional `:full_title`, `:thumb_url` and `:thumb_style`.
  Return the raw path so the renderer can apply the PhoenixKit prefix once.
- `moderatable_resources/2` — `(resource_type, scope)` → `:all` or the resource
  uuids whose comments a holder of the base `comments` key may moderate.
  Without it, comments on the type are invisible to them (fail closed)
- `mentionable/1` — `%{resource_type: ..., resource_uuid: ..., scope: ...}` → `:all`
  or the uuids of the only people who can be mentioned in that thread: suggested
  after `@`, notified, and shown by name. For a site whose users must not learn of
  each other. They need no role or permission, only an active, confirmed account.
  Without it, everyone core's search offers; a failure means nobody

### Attachment folder

Uploaded attachments land at the media root by default. To keep them next to the
commented record instead, point a hook at the folder:

```elixir
config :phoenix_kit_comments, :attachments_parent_folder, {MyApp.Media, :parent_for}

# in MyApp.Media
def parent_for(:comment_attachment, _actor_uuid, %{resource_type: "order", resource_uuid: uuid}),
  do: {:ok, order_folder_uuid(uuid)}

def parent_for(_kind, _actor_uuid, _subject), do: nil
```

It is called once per comment. Anything other than `{:ok, folder_uuid}` leaves the
files at the root, and a hook that raises or exits never fails the comment.

### Pasted files

With attachments on, a screenshot or other file pasted into the comment box is
added to the comment's attachments, with the same type, count and size limits as
the attach button. A paste that also carries text (cells copied from a
spreadsheet) is pasted as text. Where a file cannot be attached (attachments
off, or editing an existing comment) the paste is refused with a message in the
form. This runs in the `PhoenixKitCommentsPasteFiles` hook, which core adds to
the host's `LiveSocket` from the module's `js_sources/0` like the module's other
hooks; no host setup.

### Dropped files

A file dragged from the desktop onto the comment box is attached the same way as
a pasted one, with the same limits and refusals; the box shows a dashed "Drop
files to attach" overlay while the file is over it. (Before, the browser could
open the file in the tab instead.) Same hook, no host setup.

### Keeping attachments out of the media trash

An attached file is in use, but the media page cannot tell. Set

```elixir
config :phoenix_kit, :file_removal_guard, PhoenixKitComments.RemovalGuard
```

and the media browser refuses to trash or delete a file a comment shows, and
says so. Core takes one guard module, so a host with its own calls
`PhoenixKitComments.RemovalGuard.places/2` from it and appends the result.
The dialog names only resources the viewer may moderate; other uses still block
removal with a private label.

Deleting a comment keeps its attachments (it is a soft delete), so it does not
free the file. A moderator frees it with **Remove attachment** in the comment's
window on the moderation page, which shows each attachment as the thread does;
the comment stays, the removal is logged (`comments.media_detached`), and the
file can then be trashed. When the attachment is all the comment shows, the
window offers **Delete comment and remove attachment** instead
(`PhoenixKitComments.delete_comment_with_attachment/3`).

### Live updates across sessions

`CommentsComponent` keeps the **posting** user's own view fresh automatically.
To also update *other* connected users (e.g. a comment-count badge or an open
thread on another screen) when anyone comments, edits, deletes, or reacts, subscribe
the host LiveView to the resource's comment activity:

```elixir
def mount(_params, _session, socket) do
  # Subscribe in the connected branch only — mount runs twice.
  if connected?(socket) do
    PhoenixKitComments.subscribe("order", order_uuid)
  end

  {:ok, socket}
end

# Fired for create / edit / delete / reaction across every session viewing the resource.
def handle_info({:comments_updated, %{resource_type: _, resource_uuid: _, action: _action}}, socket) do
  # action is :created | :updated | :deleted | :reaction

  # The component does not subscribe by itself: tell an open thread to reload.
  send_update(PhoenixKitComments.Web.CommentsComponent, id: "comments", loaded?: false)

  {:noreply, refresh_comment_counts(socket)}
end
```

The broadcast payload mirrors the `{:comments_updated, …}` message the component
already sends to its own host, so you have one message contract for both local
and remote updates. The PubSub server is resolved via `PhoenixKit.PubSubHelper`
(configure with `config :phoenix_kit, pubsub: MyApp.PubSub`).

### Counting comments for many resources at once

When rendering a list of commentable resources (e.g. one count badge per row),
pass a **list** of UUIDs to `count_comments/3` to get a `uuid => count` map in a
single grouped query instead of N separate counts:

```elixir
# One query; every requested uuid is present, missing ones as 0.
PhoenixKitComments.count_comments("order", [uuid_a, uuid_b, uuid_c])
#=> %{uuid_a => 3, uuid_b => 0, uuid_c => 7}
```

It honors the same `:status` / `:include_deleted` options as the scalar form.

By default only deleted comments are left out, so comments waiting for
approval and hidden ones are counted (the same goes for `list_comments/3` and
`count_replies/2`). For a badge that matches the thread a reader sees, ask for
the published ones:

```elixir
PhoenixKitComments.count_comments("order", [uuid_a, uuid_b, uuid_c], status: "published")
```

### Settings

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `comments_enabled` | boolean | `false` | Enable/disable the module |
| `comments_moderation` | boolean | `false` | Require approval for new comments |
| `comments_rich_text` | boolean | `true` | Use the Leaf rich-text editor in the composer (see [JavaScript wiring](#javascript-wiring)) |
| `comments_max_depth` | integer | `10` | How many levels a thread may have, the first comment included (1–50; 1 means no replies) |
| `comments_max_length` | integer | `10000` | Maximum comment length in characters (100–100,000) |
| `comments_attachments_enabled` | boolean | `false` | Allow attachments and voice notes (pasting and dropping files need it) |
| `comments_max_attachments` | integer | `4` | Attachments per comment (1–10) |
| `comments_attachment_max_size_mb` | integer | `20` | Size cap per file, clamped by the global `storage_max_upload_size_mb` |
| `comments_giphy_enabled` | boolean | `false` | Show the Giphy picker (needs an API key) |
| `comments_giphy_api_key` | string | `""` | Giphy API key |
| `comments_giphy_rating` | string | `"g"` | Maximum Giphy rating: `g`, `pg`, `pg-13` or `r` |

All of them are managed from Settings → Comments.

### Moderation Workflow

When `comments_moderation` is enabled:

- An author's edit that changes a published comment sends it back to
  `"pending"`; a moderator's edit stays published
- Authors keep seeing their own pending comments in the thread, marked
  "Awaiting approval"; nobody else does
- New comments start with status `"pending"`, and the poster is told it awaits approval
- Moderators approve (`"published"`) or hide (`"hidden"`) them, one at a time or in bulk
- Approved comments become visible to all users
- Hidden comments remain stored but are not shown; one with published replies
  shows as a `[removed]` placeholder so the replies stay readable (as for a
  deleted one)
- Approve never brings back a deleted comment; Restore does (back to `"pending"`
  while moderation is on)
- `status` is never taken from params: `create_comment/4` and `update_comment/3`
  read it from an atom key only, and the changesets do not cast it

### Permissions

The module declares permissions via `permission_metadata/0`:
- `"comments"` — the moderation dashboard, limited to comments on records the
  viewer manages (each handler's `moderatable_resources/2` answers which);
  authors are shown by name, not email
- `"comments.moderate_all"` — moderate every comment on the site, with emails
- `"comments.settings"` — the settings page (on/off switch, limits, Giphy key,
  resource paths)

Roles that held `"comments"` before the sub-keys existed are granted both once,
at boot. Check sub-keys with `Scope.can?/2`.

### CSS

No setup: the module declares `css_sources/0`, and core's
`:phoenix_kit_css_sources` compiler (added to your `mix.exs` compilers by
`mix phoenix_kit.install`) writes the Tailwind `@source` for its templates into
`assets/css/_phoenix_kit_sources.css`.

### Embedding the composer

The Leaf version supplied by PhoenixKit 3.15 sends edits and mention
requests directly to the comments component via `notify`. Existing
`use PhoenixKitComments.Embed` declarations can stay in place.

If you set `config :phoenix_kit_comments, :leaf_notify, false`, the host
LiveView must forward editor changes so the composer can submit the draft.
Add the following hook in each host LiveView that embeds comments.

```elixir
defmodule MyAppWeb.OrderLive do
  use MyAppWeb, :live_view
  use PhoenixKitComments.Embed        # attaches the forwarding hook
end
```

`Embed` uses a lifecycle hook rather than injecting a `handle_info/2` clause,
so it composes with a host that already has its own.

The component also sends `{:comments_updated, _}` to its host after a create,
edit or delete. If your LiveView defines `handle_info/2`, handle this message
alongside its other clauses. Put any catch-all last.

```elixir
def handle_info({:comments_updated, _payload}, socket), do: {:noreply, socket}
def handle_info(_msg, socket), do: {:noreply, socket}
```

## JavaScript wiring

The comment composer's optional features rely on JS hooks that **the host
application must register** in its `LiveSocket`. If a hook isn't registered, the
feature that uses it won't work — most notably the **Leaf rich-text editor will
hang on its loading text with no server-side error or log line**.

In your `app.js`:

```js
// Leaf rich-text editor (used by the comment composer when comments_rich_text is on)
import "../../deps/leaf/priv/static/assets/leaf.js"

let liveSocket = new LiveSocket("/live", Socket, {
  params: { _csrf_token: csrfToken },
  hooks: {
    ...(window.LeafHooks || {}),
    // ...your other hooks
  },
})
```

Under a nonce-based Content-Security-Policy the editor is given the page's
nonces (`config :phoenix_kit, csp_nonce_assign_key: …`).
For the initial render, run the plug that assigns the nonces before
`PhoenixKitWeb.Plugs.Integration` in the browser pipeline. A page in a
`live_session` of your own, outside core's, also needs
`session: {PhoenixKitWeb.CSP, :live_session, []}` and
`on_mount: [PhoenixKitWeb.CSP]`, or an editor opened after the page connected
gets none. With a style nonce Leaf moves its inline `style` attributes to its
hook, so the `leaf.js` the page serves must match the Leaf in your lock.

If you don't want rich text — or can't wire the JS — set `comments_rich_text` to
`false` in settings, or pass `rich_text={false}` to the component. The composer
then falls back to a plain `<textarea>`, which needs no JS and always works:

```heex
<.live_component
  module={PhoenixKitComments.Web.CommentsComponent}
  id="comments"
  resource_type="post"
  resource_uuid={@post.uuid}
  current_user={@current_user}
  rich_text={false}
/>
```

## Architecture

```
lib/
  phoenix_kit_comments.ex              # Context + PhoenixKit.Module behaviour
  phoenix_kit_comments/
    schemas/
      comment.ex                       # Polymorphic comment schema with threading
      comment_like.ex                  # Like tracking (one per user, kept by the context)
      comment_dislike.ex               # Dislike tracking (one per user, kept by the context)
      comment_media.ex                 # A comment's attachments, by position
    web/
      comments_component.ex            # Embeddable LiveComponent
      index.ex                         # Admin moderation dashboard
      settings.ex                      # Admin settings page
      markdown.ex                      # Sanitised markdown renderer
    activity.ex                        # Activity-log lines for every mutation
    attachments.ex                     # Where uploaded attachments are placed
    embed.ex                           # `use` in a host LiveView to forward Leaf events
    file_references.ex                 # Attachment columns for core's orphan-file check
    migrations.ex                      # This module's versioned migration chain
    removal_guard.ex                   # Keeps attached files out of the media trash
    resource_handler.ex                # Behaviour for resource handlers
```

### Images in comments

Markdown images (`![alt](url)`) are shown inline only from this site (a relative
path or its own host) and from Giphy over HTTPS. Any other image is rendered as a
link to it, so a reader's browser never fetches a third party's image (a tracking
pixel) just by showing the comment. Attachments are unaffected.

### Comment statuses

| Status | Description |
|--------|-------------|
| `"published"` | Visible to all (default when moderation is off) |
| `"pending"` | Awaiting moderator approval |
| `"hidden"` | Hidden by a moderator |
| `"deleted"` | Soft-deleted |

### Database tables

- `phoenix_kit_comments` — comment records (UUIDv7 primary keys). The module's
  migration V2 (0.10.0) adds `acting_user_uuid` and `acting_display_name`; run
  `mix phoenix_kit.update` after upgrading
- `phoenix_kit_comments_likes` — like records, one per `(comment_uuid, user_uuid)`
- `phoenix_kit_comments_dislikes` — dislike records, one per `(comment_uuid, user_uuid)`
- `phoenix_kit_comment_media` — attachments, linking stored files to comments by position

One reaction per user is kept by `like_comment/2` and `dislike_comment/2`, which
lock the comment row; the tables have no unique index on `(comment_uuid,
user_uuid)`, so a row written around those functions can duplicate one.

## Development

```bash
mix deps.get       # Install dependencies
mix test           # Run tests (includes the JS hooks' tests when node 20+ is installed)
mix precommit      # The gate: compile, unused deps, hex.audit, format check, credo, dialyzer
mix format         # Format code
mix credo          # Static analysis
mix dialyzer       # Type checking
mix docs           # Generate documentation
```

## Troubleshooting

### Comments not appearing
- Verify `comments_enabled` is `true` in settings
- Check that the resource type matches exactly (case-sensitive)
- Ensure the current user is authenticated and passed to the component

### CSS classes missing
- Check that `:phoenix_kit_css_sources` is in your `mix.exs` compilers and
  `assets/css/app.css` imports `./_phoenix_kit_sources.css`
- Run `mix assets.deploy` to rebuild CSS

### Comment editor stuck on a loading word ("Polishing…", etc.)
- The Leaf rich-text editor's JS hook isn't registered in your `LiveSocket`.
  See [JavaScript wiring](#javascript-wiring) — import Leaf's JS and spread
  `window.LeafHooks` into your hooks.
- Or disable rich text: set `comments_rich_text` to `false`, or pass
  `rich_text={false}` to the component to use the plain-textarea fallback.

### Permission denied errors
- Verify the user has the `"comments"` permission (and `"comments.settings"` for the settings page)
- A base-key holder sees only comments on records a handler's `moderatable_resources/2` returns

## License

MIT — see [LICENSE](LICENSE) for details.
