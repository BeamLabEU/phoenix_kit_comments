# Changelog

All notable changes to PhoenixKitComments will be documented in this file.

## 0.12.0 - 2027-01-02

No migration. **Requires PhoenixKit 3.15.0** (`>= 3.15.0 and < 4.0.0`; it was `>= 3.14.1`): update core and this module together (`mix deps.update phoenix_kit leaf phoenix_kit_comments`) and reload the site's `phoenix_kit.js`.

### Added

- **Ukrainian translation** (#65).
- **A resource handler can decide who can be mentioned in a thread**: the optional `mentionable/1`
  callback of `PhoenixKitComments.ResourceHandler`, asked with
  `%{resource_type: type, resource_uuid: uuid, scope: scope}`, answers `:all` or the user uuids. Nobody
  else is then suggested after `@`, notified, or shown by their current name, a mention typed by hand
  included, for new comments, edits and approvals alike. The people on the list need no role or
  permission, only an active, confirmed account. A handler that fails means nobody.
  A type whose handler has no such callback works as before.
- **`mention_records={false}` on `CommentsComponent`** offers people (`@`) without records (`#`).
- In a thread with either limit the component answers the plain textarea's search itself, so the page
  needs no `use PhoenixKit.Mentions.Live`.

### Changed

- **Comment times, the counters, badges, pager and empty state of the moderation page are core's
  components.** Times read "1 day ago" where they said "yesterday", and a date from this year has no
  year. The `PhoenixKitCommentsTimeAgo` hook is gone.
- **The migration version is read through core's `ModuleChain`.** A version that cannot be read (a
  failed query, a dead connection) is reported by `mix phoenix_kit.update` and `phoenix_kit.status`
  instead of counting as "not installed".

### Fixed

- **The button that ends a voice recording says "Attach recording".** It said "Send", but the clip is only
  attached, and is posted with the comment.
- **Removing the attachment that is all a comment shows no longer risks the comment.** The comment was
  deleted before the attachment was checked, so a refused removal, or text added since the window was
  opened, lost it. `delete_comment_with_attachment/3` does both or neither.
- **An approved comment's mentions are checked with every role its author holds.** With the role
  switcher on, `mentionable/1` was asked for the author's default role only, and a mention written
  under another role notified nobody.
- **A person writing for an organization was notified when they mentioned themselves.** Only the
  organization's account counted as the writer.
- **The rich editor's `@` list showed the same grey icon for everyone.** It now shows each person's
  photo, else their initials, as the plain textarea's list does. An entry of
  `mention_people` can carry an `avatar` too.

## 0.11.0 - 2026-12-28

No migration. **Requires PhoenixKit 3.14.1** (`>= 3.14.1 and < 4.0.0`; it was `>= 3.12.0`): update core and this module together (`mix deps.update phoenix_kit leaf phoenix_kit_comments`). If attachments are on, 0.9.0 and 0.10.0 crash the page on core 3.13.0 and later; this release fixes it.

**Behaviour to know about before upgrading:** under Require Moderation an author's edit of a published comment now waits for approval, and hiding a comment now removes its words from the mention notifications it sent, for good.

### Added

- **`text_transform` on `CommentsComponent`**: `(stage, text -> text)`, the host's rewrite of what people type. `:write` runs on a new comment, a reply or an edit as submitted; `:edit` on the stored text an edit box opens on and on a picked `@` / `#` suggestion. A host can let people type `#ACME-42` and store the full mention. A host function that raises, exits or answers no text leaves the text as written. Text that becomes too long once expanded is refused with a message giving the final length and the limit.
- **Attachments in the moderation window.** The comment's files are shown as the thread shows them, and each has a **Remove attachment** button. This is the way to free a file for deletion from the media library, since deleting a comment keeps its attachments. New `PhoenixKitComments.detach_comment_media/3`, logged as `comments.media_detached`; it refuses (`{:error, :only_content}`) to leave a live comment blank.
- **Authors see their own comments waiting for approval**, marked "Awaiting approval", and can still edit or delete them. `get_comment_tree/3` takes `viewer_uuid:` for this.
- **`:require_status` on `update_comment/3`**: the edit is written only if the stored comment is in the given status, else `{:error, :status_changed}`.

### Changed

- **Require Moderation covers edits.** An author's changed text sends a published comment back to `pending`, and its new mentions notify people only after approval. A moderator's edit stays published.
- **Hiding a comment removes its words from mention notifications**, as deleting does. The people mentioned keep the notification and its link; approving the comment later does not bring the words back or notify them again. Hide, single and bulk, asks for confirmation first.
- **Reply carries the draft with it.** Text, staged files and the picked GIF move into the reply box together; the typed text used to be lost.
- Reply is not offered where the thread is already at its maximum depth.
- Metadata from `form_extras` is limited to 50 keys of up to 100 characters, with values no longer than the comment length limit. Anything over is dropped.
- On the settings page, adding a link pattern for a type that already has one, or that its module already links, is refused instead of replacing it silently or saving a pattern that is never used.
- The docs say that `list_comments/3`, `count_comments/3` and `count_replies/2` include pending and hidden comments; pass `status: "published"` for what readers see.
- **The core floor is 3.14.1.** Dependencies updated (`phoenix_kit` 3.14.1, `leaf` 0.17.2, `mdex` 0.16.0, `plug` 1.21.0 and others in the lock).

### Fixed

- The page no longer crashes on core 3.13.0 and later when attachments are on (the voice recorder was missing attributes core now reads).
- An edit form keeps what was typed when the save is refused (too long, empty); the plain text box went back to the stored text.
- An author's edit saved at the moment a moderator approves the comment is kept and sent for approval, instead of being dropped with "no longer available". An edit racing a hide or delete no longer rewrites the comment.
- "Post as project" keeps the person's choice while they type, and a failing host `verify` no longer takes the page down.
- Changes on one settings tab are no longer lost when switching to another tab before saving.
- A comment with a GIF or attachment can have its text cleared in the plain text editor.
- A refused moderation change, reaction or attachment removal no longer rolls back a transaction the host has open around it.
- The moderation page never shows an organization's internal placeholder email; it shows the contact address or the name.

### Security

- Image and GIF addresses are read as a browser reads them, so an address using a backslash, a control character or a `user@` part can no longer pass as this site's or Giphy's and make readers' browsers fetch from another server. The thread and the moderation page print only GIFs served by Giphy.
- A deleted comment kept as a placeholder for its replies no longer hands its text, files or GIF to the page.

## 0.10.0 - 2026-12-16

**Migration V2** — run `mix phoenix_kit.update` after upgrading to add the acting-person columns to `phoenix_kit_comments`. **Requires PhoenixKit 3.12.0** (`>= 3.12.0 and < 4.0.0`; it was `>= 3.11.0`, bringing Leaf `~> 0.15`): update core and this module together (`mix deps.update phoenix_kit leaf phoenix_kit_comments`).

### Added

- **The person behind an organization's comment.** A comment written in an organization's acting session keeps the organization as its author (`user_uuid`, `author_display_name`) — so edit/delete rights, handler callbacks and counts work as before — while recording the person in `acting_user_uuid` (set to `nil` if the person is deleted) and freezing their display name in `acting_display_name` (`Comment.acting_person_name/1`, `Comment.put_acting_user/2`).
- **Migration V2** (`PhoenixKitComments.Migrations`) adds `acting_user_uuid`, `acting_display_name`, the `fk_comments_acting_user_uuid` foreign key (`ON DELETE SET NULL`) and the partial `phoenix_kit_comments_acting_user_uuid_idx` index to `phoenix_kit_comments`. Additions only, safe on top of both core's tables and V1; `ExpectedSchema` regenerated.
- **`acting_person` on `CommentsComponent`**: chooses what the thread header shows for a comment written for an organization — `:organization` (default, unchanged), `:person` (the person's name and avatar), `:both` (`"Organization · via Person"`), or a function `(comment, scope -> mode)` asked per comment with the viewer's scope (raises, exits or unknown values fall back to `:organization`). Comments without a recorded person and project-voice comments always show as before.
- **Server-only `:acting_user` and `:impersonated_by_uuid` on `create_comment/4`** (atom keys only; string keys are dropped). `:acting_user` takes a uuid or `%{uuid: uuid, display_name: name}`; `nil` or `user_uuid` itself records nobody, and an unknown person returns `{:error, :invalid_acting_user}` (also checked by `precheck_create/5`). `:impersonated_by_uuid` is logged to the activity entry only and never stored on the comment.
- **Moderation page and translations**: the moderation list and detail modal print `"Organization · via Person"` (`CommentsComponent.author_via_person/2`) using the frozen name (never an email), translated in all eight locales (`en`, `de`, `es`, `et`, `fr`, `it`, `ru`, `zh`).

### Changed

- **Activity entries carry the acting person and impersonator.** `CommentsComponent` reads actor options through core's `PhoenixKitWeb.Actor.opts/1` (from `pk_scope` when it matches `current_user`, otherwise from `current_user`) and forwards them on create, edit and delete, so `comments.comment_created`, `_updated` and `_deleted` activity entries carry `acting_user_uuid` and `impersonated_by_uuid`.
- **Gravatar pictures in a thread follow the viewer's `users` access.** A Gravatar URL carries a hash of the person's email, so, like core's person chips, a comment's avatar is a Gravatar only for a viewer with `users` access. Everyone else sees the person's uploaded picture or their initials. This applies to every comment avatar, not only an acting person's.
- **`precheck_create/5` checks the whole comment when uploads are staged.** With `entry_count > 0` it builds the changeset `create_comment/4` would insert, so a U+0000 in metadata or in a given name (`{:error, :invalid_content}`) or any other changeset error (the new reason `{:error, :invalid_comment}`) is refused before a file is consumed, and the upload stays staged for the person to correct.
- **The core floor is 3.12.0** (`>= 3.12.0 and < 4.0.0`).
- Dependencies updated (`phoenix_kit` 3.12.0, `leaf` 0.16.0, `phoenix_live_view` 1.2.18, `phoenix` 1.8.19, `mdex` 0.15.2 and others in the lock).

### Fixed

- A value in `:attachment_file_uuids` that is not a uuid string (a file struct, for one) is refused with `{:error, :invalid_file_uuid}`.
- Avatar initials are drawn from the name the comment was posted under, so they stay the same after the person is renamed.
- Cleared an ExDoc warning in `PhoenixKitComments.Migrations` referencing the hidden `ExpectedSchema` module.

## 0.9.0 - 2026-12-06

No migration. **Requires PhoenixKit 3.11.0** (`>= 3.11.0 and < 4.0.0`; it was `>= 3.5.0`): update core and Leaf together with this release (`mix deps.update phoenix_kit leaf phoenix_kit_comments`). Leaf comes from core and must be 0.14 or later. The `leaf.js` the page serves must match the Leaf in your lock.

### Changed

- **Comments are drawn as the composer showed them.** The body is rendered by Leaf's own renderer (`Leaf.Markdown.to_html/2`). Struck text (`~~…~~`) and tables, which the composer's toolbar writes, show as struck text and tables instead of literal tildes and pipes. A single tilde stays a tilde. An empty line the writer left is kept. The sanitiser and the image rule run on the result exactly as before. `comment_markdown_styles/1` gains rules for tables.
- **The core floor is 3.11.0.** The fallbacks for older cores are gone. The page's CSP nonces are read from `PhoenixKitWeb.CSP` directly. A deleted comment always stops being quoted in its mention notifications (`Mentions.forget_source/2`). Every mention is core's person chip, and this module's own chip is removed.
- Dependencies updated (PhoenixKit 3.11.0 and Leaf 0.14.1 in the lock).

### Fixed

- **The Leaf editor works under a nonce-based Content-Security-Policy.** Every Leaf the thread renders (the composer for a new comment or a reply, and the edit form) is given the page's script and style nonces. Without them, a policy without `'unsafe-inline'` blocked the editor's inline stylesheet and diagnostic script. This covers the first (dead) render as well as an editor opened after the page connected. A host page in a `live_session` of its own, outside core's, needs `session: {PhoenixKitWeb.CSP, :live_session, []}` and `on_mount: [PhoenixKitWeb.CSP]` (README → "Embedding the composer").
- A broken cropped thumbnail on the moderation page is removed by this module's own `data-pkc-img-error` listener, so its frame's placeholder colour shows. It relied on core's `data-pk-img-error`, which older cores lacked.

## 0.8.0 - 2026-11-29

No migration, no core floor change (still `>= 3.5.0 and < 4.0.0`). Hosts that select the composer's DOM ids, or rely on `on_comment_published/3` firing only on approval, should read **Changed**.

### Added

- **`composer_start_open`** on `CommentsComponent`: the editor shows at the main position from the first render instead of a "Write comment" button. It stays open after a post; while a reply box is open the reply has it. The always-open box has no Cancel. A box opened at the other position of `:both` still has one.
- **`:thumb_style`** in a handler's `resolve_comment_resources/1` answer: the moderation list draws that thumbnail as an `<img>` placed by the style (a person's avatar crop) instead of a CSS background, which no crop can place.
- **More attachment types.** Spreadsheets, presentations, OpenDocument, RTF, CSV and ZIP files are accepted alongside PDF and text. Audio and video are also accepted by extension, so a recording a browser sends with no type is no longer refused. An untyped or generic upload gets its MIME type from its extension (`PhoenixKitComments.Attachments`).
- Deleting a comment asks core to stop quoting it in the mention notifications it sent (`Mentions.forget_source/2`, used when the installed core has it).

### Changed

- **`on_comment_published/3` fires on a comment's FIRST publication, whatever the path:** approval from pending, pending → hidden → approved, a restore that publishes, or a server-side `update_comment/3` with `status: "published"`. It never fires on a re-approval. The comment records this in a server-owned `metadata["published_once"]` (`Comment.published_key/0`, `Comment.first_publication?/1`). The key is restored from the stored row whatever metadata a client sends, and `update_metadata/2` / `merge_metadata/3` drop it from a patch. A comment from before the key counts as first only while pending, and its first status change writes the key.
- **Mentions ping only for a published comment.** A comment held for moderation pinged and quoted its mentions at once. It now pings nobody until it is published, then pings as its author, and a comment never approved never pings. Delivery re-reads the comment under its row lock, so a comment hidden or deleted meanwhile is not quoted. `PhoenixKitComments.sync_comment_mentions/2` is the one place this happens.
- **`update_comment/3` works on the stored row**, read under `FOR UPDATE`, rather than on the caller's struct, so a stale struct cannot write back an obsolete status. A row that is gone returns `{:error, :not_found}`, which the component answers by refreshing the thread.
- **DOM ids are built from the component id, not its CID.** These are the composer form, paste wrapper, GIF search, edit and decoration forms, and audio recorder. A CID restarts at 1 in every LiveView, so a page and a popup LiveView both rendered `comment-composer-1-top`, and one form was dropped. The ids are now `comment-composer-<component id>-<position>` and so on. The plain textarea's id changes after each post.
- A mention is drawn with core's `UserInfo.person_chip/1` where core has it, with the viewer's scope, so staff see a person's picture as they do elsewhere in core. An older core keeps this module's chip.
- The composer's discard button is "Cancel" (it was "Hide"), and the attach menu reads "Upload a file" and "Record audio".
- Dependencies updated (PhoenixKit 3.10.0 in the lock, Leaf 0.13.5, MDEx 0.14.9, Etcher 0.29.3, db_connection 2.10.3 and others).

### Fixed

- **The comment thread and the admin pages work under a nonce-based `Content-Security-Policy`** (`script-src 'self' 'nonce-…'`, no `'unsafe-inline'`; see core's `guides/content-security-policy.md`). Everything here also works on core 3.5.0.
  - The comment's action menu (Edit, Delete) closed after a choice with an inline `onclick`, and the GIF search field ignored Enter with an inline `onkeydown`. No nonce can cover an attribute, so both are now attributes (`data-pkc-blur`, `data-pkc-no-enter`) handled by two delegated listeners in `phoenix_kit_comments.js`, the module's own bundle. A host must serve the regenerated `phoenix_kit_modules.js` (a recompile does it).
  - The two inline `<style>` blocks (the component's, and `comment_markdown_styles/1`) carry the host's style nonce through the new `PhoenixKitComments.Web.CSP.nonce/1`, which asks core's `PhoenixKitWeb.CSP` when the installed core has it and renders no attribute otherwise.
- New `test/csp_inline_tags_test.exs` fails on an inline handler or an inline `<script>`/`<style>` without the nonce in `lib/`, and on handler markup, an unstamped `<style>`/`<script>` or `eval` in the bundle.
- The posted text stayed in an always-open composer, so Post could be pressed again. The Leaf editor is now emptied and the plain textarea re-keyed after a post.
- Cancel on a reply dropped the text and the GIF but kept the staged files, and a later comment could carry them.
- A staged file on a reply box appeared only after the next click (the box read a snapshot of the uploads).
- A comment link to a record whose path already ends in a fragment (`#task-…`) had two fragments and never jumped to the comment.
- Switching an always-open composer to another resource left the old draft in the editor.
- The audio recorder's id is safe in a CSS selector when the component id holds a colon.
- An uncropped moderation-list thumbnail stays a CSS background, with no broken-image glyph on the core floor.
- A failed mention delivery is logged (by error type, never the comment) instead of swallowed.

## 0.7.0 - 2026-11-23

No migration, no core floor change (still `>= 3.5.0 and < 4.0.0`). Hosts using the rich (Leaf) editor get the mentions popup best on Leaf 0.11+ (`notify`).

### Added

- **`@` and `#` mentions in the rich (Leaf) editor.** The composer, reply and edit forms offer People and Records suggestions through Leaf's `notify`; the component answers `:leaf_suggest` itself (core's `Mentions.search/3` under the event scope, after the host's `mention_people` for `@`). A Leaf without `notify` gets no suggestions rather than crashing a host that has only a `{:leaf_changed, _}` clause. `mention_warning` results are tied to the draft they were computed for and re-asked only when the set of mentioned people changes.
- **A mentioned person shows as a chip** in a posted comment: their avatar and name, linked when the mention resolves to a page, inline in the paragraph and never underlined. Built on the server after the sanitiser, so nothing a writer typed reaches the page unescaped; a mention inside a link, code span or autolink stays plain `@Name`; `withhold_mention_titles` keeps the plain name; the accounts of every mention on a page are read in one query.
- Translations for the composer's People and Records suggestion headings in every catalog.

### Changed

- `PhoenixKitComments.Embed` forwards `{:leaf_suggest, _}` as well as `{:leaf_changed, _}` for this module's editors. A `:leaf_suggest` that reaches the host LiveView goes through `forward_leaf_event/2` to the same component clause.
- Dropped the older-core fallbacks now that the floor is 3.5.0 (`RemovalGuard` always adopts core's behaviour).
- The moderation page's annotation link for a file comment shares `CommentsComponent.with_annotation/2` with the thread's comment links.
- Dependencies updated (Leaf 0.13.2, MDEx 0.14.7, Etcher 0.29.1, Hackney 4.12.4 and others); `ex_aws_ec2` is no longer locked.

### Fixed

- A visual-mode mention forwarded from a host was stored as escaped text, so the mention warning never fired and nobody was notified; a forwarded draft or reply is now unescaped like the notify path and the edit form.
- A file comment whose resolved URL is `nil` no longer crashes the annotation link helper.
- Mention chips render correctly on supported PhoenixKit hosts.

## 0.6.0 - 2026-11-09

Needs PhoenixKit 3.5.0 (run its `mix phoenix_kit.update`). No migration of this module's own.

⚠️ To check in a host:

- **`status` is server-only.** Neither `Comment.changeset/3` nor the new `Comment.update_changeset/3` casts it; `Comment.put_status/2` sets it, and `create_comment/4` / `update_comment/3` read it from an atom key only. String-keyed attrs to `create_comment/4` are read for `"content"`, `"parent_uuid"` and `"metadata"` only.
- **Status transitions refuse what makes no sense** and are decided on the locked row: approve and hide a deleted comment → `{:error, :comment_deleted}`, restore one that is not deleted → `{:error, :not_deleted}`, delete a deleted one → `{:error, :already_deleted}`. A transition to the current state returns `{:ok, comment}` with no callback, audit row or broadcast.
- **A reply to a comment on another record**, or with a malformed parent, is refused with `{:error, :invalid_parent}`.
- `update_comment/3` changes only `content` and `metadata`; it can no longer move a comment or change its author.

### Changed

- **Core pin raised to `>= 3.5.0 and < 4.0.0`.** Voice notes are now core's `<.audio_recorder>`, recording into the composer's own upload, so a clip is staged, limited and cancelled like any picked file; 3.5.0 is the first core that has it, and the floor makes sure no host loses voice notes by upgrading this module alone. The module's own recorder hook (`PhoenixKitCommentsAudioRecorder`) is gone.
- **A compact thread.** No card around it and no count in the title; flat rows with a small avatar, the name and a live, localised "time ago" on one line, the actions quiet until hover (always shown on touch); replies hang off a line under their parent; attachments as a thumbnail strip; an editor that grows with its text, the character count shown only near the limit.
- **A new comment shows up next to its box.** A box on top lists the newest first, a box at the bottom the oldest first and follows the newest while the reader is at the bottom (`order`: `:auto` by default, or `:newest_first` / `:oldest_first`). Replies keep the order they were written in.
- A success ("Comment added", deleted, updated) is a toast that leaves by itself; errors stay next to what failed. A comment posted as a person shows their face, only one posted as the project the project mark.
- A hidden or pending comment with published replies stays in the thread as a `[removed]` placeholder, its text and media blanked by `get_comment_tree/2` itself, so the replies show again and the count matches what is shown.
- **Images in a comment** stay inline only from this site or from Giphy over HTTPS; any other becomes a link, so reading a comment never makes the browser fetch a third party's image.
- `bulk_update_status/3`, `bulk_approve/2` and `bulk_hide/2` route each row through the matching single-row function, so callbacks, audit rows and refusals are the same as one by one.
- Settings writes go through one `update_settings_batch/2` carrying the actor; Reset no longer switches the module off or erases the Giphy key; the on/off switch is written only when it changed.

### Added

- **Translations for German, Spanish, French, Italian and Chinese** (`de`, `es`, `fr`, `it`, `zh`), and the English, Estonian and Russian catalogs completed and corrected. Permission and tab labels are translated too.
- **Pasted and dropped files become attachments.** A paste carrying files and no text, or a file dragged in from the desktop, takes the attach button's path with the same limits; where nothing can be attached the composer says why. A body still carrying an inline `data:` image is refused.
- **`PhoenixKitComments.RemovalGuard`** answers core's file removal guard (`config :phoenix_kit, :file_removal_guard, …`), so the media page refuses to trash a file a comment shows.
- `file_references/0` (`PhoenixKitComments.FileReferences`): core 3.0's orphan check no longer covered this module's tables.
- `PhoenixKitComments.moderation_enabled?/0`, `giphy_url?/1` and `Comment.update_changeset/3` / `put_status/2`. With moderation on, the poster is told the comment awaits approval.
- The JS hooks' own tests run inside `mix test` (`test/js_hooks_test.exs`, when node is installed).

### Fixed

- **Comment attachments were taken for orphaned files on core 3.0**, and "Delete all orphaned" trashed them.
- **The thread's messages were never shown**: a LiveComponent's `put_flash` goes nowhere. They render in the thread, where the person is looking, until their next action.
- **One crafted comment crashed every render of its thread** (nested metadata in an attribute).
- **The markdown sanitiser left `style` and `class`** on `span`, `code`, `pre` (and `class` on `div`), so a comment could draw over the reader's page.
- **Bulk moderation was unreachable**: its bar sat outside core's bulk-select scope and never showed.
- **Hide undeleted a deleted comment**, a crafted restore published a hidden one, and a repeated delete fired `on_comment_deleted` and logged again.
- **Reactions deadlocked** (like against undislike in two tabs). Every path locks the comment first; a switch fires both callbacks; counters clamp at zero.
- A missing author or comment raised `Ecto.ConstraintError` (the changesets named the wrong foreign keys). A NUL byte in a body, metadata or a search raised from Postgres. `list_all_comments/1` raised on `per_page: 0` or a huge page, and a malformed user filter listed every comment.
- An edit saved into a comment deleted or hidden meanwhile; a malformed or unknown event crashed the host page; a rejected upload left "Wait for uploads to finish." on screen; a double-clicked ✕ on a staged file crashed the page; `composer_position: nil` still allowed replies; `withhold_mention_titles` did nothing; every keystroke re-rendered every comment's markdown.
- The voice recorder answered every thread on the page; the chat-scroll hook scrolled the page behind a drawer and ignored a comment link's place.
- Admin path templates accepted an off-site (`//host`) or `javascript:` link; adding one overwrote what another admin had saved; an overflowing page number or crafted params crashed the moderation page.
- A resource handler's exception or exit was logged with the comment in it; now only its shape.
- PubSub topics and payloads lower-case the resource uuid, so a subscriber no longer misses a create sent with another spelling.
- A mixed-case migration prefix could not be re-run.

## 0.5.0 - 2026-10-27

### Changed

- **Core pin widened to `>= 2.65.0 and < 4.0.0`:** works with core 3.x (core 3.0 stops creating the module tables; this module's own chain builds its tables). The floor is the first core with the `file_references/0` and `expected_schema/0` callbacks, which now carry `@impl PhoenixKit.Module`.

### Added

- **The module supplies the manifest of its 4 tables** (`expected_schema/0`, `PhoenixKitComments.ExpectedSchema`), so `mix phoenix_kit.repair` and `mix phoenix_kit.doctor` check and repair them again, now from the module's own chain instead of core's manifest. Generated from `PhoenixKitComments.Migrations` by core's `dev_docs/squash/generate_module_manifest.exs`, never edited by hand. Core uses it from the first release after 2.64.1; before that nothing reads it. Repair is additive (it creates what is missing and reports the rest) and checks the tables only while the database is at the chain's current version. No migration.
- The module's own migration chain, `PhoenixKitComments.Migrations`
  (`migration_module/0`). V1 adopts the four tables core's chain creates for
  comments, `phoenix_kit_comments`, `phoenix_kit_comments_likes`,
  `phoenix_kit_comments_dislikes` and `phoenix_kit_comment_media`, exactly as a
  fresh core install builds them, and stamps a `pkcmt_schema:1` marker. Nothing
  changes on an existing install but the marker; from now on a change to these
  tables ships here instead of in core. A test proves the chain builds the
  tables without core (core's `PhoenixKit.TestSupport.ModuleChainCheck`).

## 0.4.10 - 2026-10-24

### Changed

- The resource-handler docs (README, `PhoenixKitComments` and
  `ResourceHandler` moduledocs) now describe `resource_links/0` on a module's
  `PhoenixKit.Module` as the first way to make commented records clickable
  and receive comment events, with `config :phoenix_kit,
  :comment_resource_handlers` as the host override. The README lists the
  reaction callbacks (`on_comment_liked/unliked/disliked/undisliked`) and
  notes that a module-declared path template gets the PhoenixKit prefix
  applied, while a Settings template is used verbatim. Docs only; behaviour is
  unchanged. (PR #45)
- Dependencies refreshed to `phoenix_kit` 2.64.1. The `phoenix_kit`
  requirement is unchanged (`>= 2.38.0 and < 3.0.0`).

## 0.4.9 - 2026-09-26

### Changed

- Requires `phoenix_kit` `>= 2.38.0 and < 3.0.0` (was `~> 2.0`): the module
  now uses core's shared toolkits, which first shipped in 2.38.0, and that
  release also carries the attribution columns.
- Comment attachments are placed through core's `Storage.ResourceFolders`
  (hook calling, uuid checking and the attach rule), so a folder that was
  trashed after the host answered is refused and the file stays at the
  media root.
- The acting user comes from `PhoenixKitWeb.Actor.opts/1` and activity is
  logged through `PhoenixKit.Activity.log/3`.

### Fixed

- A file the uploader had trashed and then uploaded again to a comment
  (storage dedupes it back to the trashed row) is restored instead of
  staying trashed. It goes into the comment's folder, or to the media root
  when there is no folder or the folder is gone.
- Restoring that file at the media root can no longer crash the upload on a
  database error; the failure is logged and the comment is still posted.

## 0.4.8 - 2026-09-15

### Added

- Comment attachments can be placed under a host-configured folder
  (`config :phoenix_kit_comments, :attachments_parent_folder, {mod, fun}`),
  instead of always landing at the media root; unset or a `nil` answer keeps
  the default. Placement uses core's `Storage.attach_file_to_folder/2`, so a
  deduplicated file homed elsewhere is linked, never moved. Documented in the
  README and AGENTS.md.

### Fixed

- The attachment folder hook can no longer crash the comment component
  mid-upload: a folder uuid that no longer exists (an FK violation core
  raises rather than returns), a non-uuid answer, and a hook that exits
  (e.g. a `GenServer.call` to a dead process) are all logged and leave the
  files at the root.
- The hook is asked once per comment instead of once per attached file.

## 0.4.7 - 2026-09-07

### Added

- Tabs on the Comments settings page — General / Moderation / Limits /
  Giphy Integration / Attachments / Resource Link Patterns, replacing one
  long single-form scroll, matching the tabbed treatment core applies to
  its own Settings pages.

### Fixed

- Page title shortened from "Comments Settings" to "Comments" to match
  the sidebar and the "bare noun" convention every other Settings page's
  breadcrumb-title follows.

## 0.4.6 - 2026-09-07

### Fixed

- Removed a duplicate page heading on the Comments settings page — it repeated the page title already shown in the top breadcrumb bar.

## 0.4.5 - 2026-08-29

A quality sweep across the module (#41) and the post-merge review pass over
it. Four of the fixes below close moderation and quota holes that a hidden
control was the only thing standing in front of.

### Fixed

- **Approve and Restore were wired to each other's context functions**
  (`Web.Index`). With moderation on, Approve called `restore_comment/2`,
  which sets `pending` — so approving a pending comment did nothing while
  flashing "Comment approved", in the one configuration where approving is
  the point. Restore called `approve_comment/2` and published a deleted
  comment that had never been approved, the exact bug `restore_comment/2`
  exists to prevent. The audit trail was inverted to match.

- **`approve_comment/2` now refuses a soft-deleted comment** with
  `{:error, :comment_deleted}` — approving must never mean undeleting. The
  row menu hides Approve on a deleted row and `bulk_approve/2` counted such
  rows as failures, but the single-row handler took whatever uuid the event
  carried, so a replayed `approve` published a deleted comment anyway. The
  rule now lives at the one place every caller passes through; use
  `restore_comment/2` to bring a deleted comment back.

- **The four single-row moderation handlers reported success unconditionally.**
  Approve/Hide/Delete/Restore discarded the context's return value and always
  flashed "Comment approved". Since `Activity.log_comment/3` only logs its
  `{:ok, _}` clause, a failed moderation left no audit row, no log line, and
  told the admin it had worked. All four now route through one helper that
  flashes the outcome and logs failures. The bulk path was given the same
  treatment: each bulk action goes through the same context function as its
  single-row menu item, so bulk Approve no longer publishes deleted comments
  or logs `comment_updated` in place of the moderation action.

- **`giphy_search` was reachable by a logged-out visitor**, who could drive
  outbound calls to Giphy with query strings of their choosing against the
  host's quota — the picker never renders for them, but the component's cid
  is addressable by anyone who can see the page. It now asks the same
  `can_post?` question `add_comment` does, and joins the module's write gate,
  so a thread left open after an admin turned comments off can no longer bill
  the host for searches either.

- **`save_decoration` privilege escalation.** The permission check asked "do
  you own this COMMENT?", while the host record it renames is selected by
  looking the comment's own client-supplied `metadata` up in the host's
  decorations map. Posting a comment with `metadata[annotation_uuid]` set to
  someone else's record, then saving a decoration, renamed a record you have
  no rights to. Decoration keys are now dropped from client-supplied metadata,
  keyed on the new `decoration_keys` attr — a static declaration, because the
  decorations registry is built from data and is empty in precisely the window
  a planted comment needs. The `send_update` payload also carries `actor_uuid`
  now, so the host can answer the question the component cannot.

- **Six handlers crashed the host LiveView on a malformed payload** —
  `update_comment_draft`, `giphy_search`, `add_comment` on `metadata=foo`, and
  `toggle_like` / `toggle_dislike` / `reply_to` / `begin_decoration_edit`
  reaching `to_string/1` on a map, closed at the one choke point
  (`find_comment_in_tree/2`). `save_edit` took a non-binary body into
  `String.trim/1`. `create_comment/4` raised on a malformed `parent_uuid`
  instead of returning a changeset error.

- **The JS hooks were dead on every LiveView navigation.** Both registered
  themselves from an inline `<script>`, which works on a hard page load and
  does nothing on a navigation: morphdom does not execute an inserted script
  and the LiveSocket hooks map is fixed at construction. They now ship via
  `js_sources/0` and are namespaced (`PhoenixKitCommentsInsertAtCursor`,
  `PhoenixKitCommentsAudioRecorder`), since the fold into
  `window.PhoenixKitHooks` is last-write-wins across every module's bundle.

- **The module kill switch never reached embedded threads.** The component
  defaulted `enabled` to `true`, so hosts embedding it without passing
  `enabled=` kept accepting writes after an admin turned comments off — and
  reading the setting into an assign was not enough either, because a
  `phx-submit` reaches `handle_event/3` directly and `update/2` does not run
  first. The gate now asks at event time.

- **Edits and deletes made from an embedded thread recorded no actor.** The
  admin page threaded `actor_uuid` into the activity log; the component's own
  edit and delete paths passed no opts at all, so the path ordinary users take
  logged "a comment was deleted" with nobody attached.

- **Three "the database may be gone" guards only caught raises.** An unowned
  checkout raises but a dead pool *exits*, so `enabled?/0`, `broadcast_change/3`
  and `notify_resource_handler/4` did not hold in the case they were written
  for — the last runs arbitrary host code after the comment has committed, so
  an exiting handler killed the LiveView for a comment that saved fine. The
  settings reads on the render path and the post-commit reaction hook got the
  same treatment. `count_comments/3` and `count_all_comments/1` degraded to
  zeros silently and now log.

- **Role checks cost up to eight queries per comment, recursively per reply,
  on every re-render** — hundreds of role queries per render on a fifty-comment
  thread. Resolved once per update instead, and re-resolved rather than frozen,
  so a host that mounts with `current_user: nil` and sends the user afterwards
  no longer renders every comment for a stranger.

- **`link_with_annotation/2`** appended a client-set `annotation_uuid` to an
  href an admin clicks with no format check, so `?annotation=x&status=y` rode
  along as extra query params. Now cast with `Ecto.UUID.cast/1`.

- **Settings-save errors logged `Exception.message/1`**, and Ecto exceptions in
  that class interpolate the offending value — which on that path can be the
  Giphy API key. The struct name only, now.

- **`approve_comment/2` and `hide_comment/2` wrote two audit rows each.**

### Changed

- **Comment card actions are reachable on touch devices.** Edit, Delete and
  Reply are revealed by `group-hover`, which a device with no hover never
  matches — so on a phone or tablet they rendered at zero opacity with no way
  to reveal them. A `[@media(hover:none)]` variant now shows them at rest.
  Nothing changes for a mouse.

- **Status badges printed the raw DB enum** next to a filter dropdown showing
  the translated word — a Russian admin saw "Опубликовано" in the filter and
  "published" in the badge. Resource-type filter labels used
  `String.capitalize/1`, rendering `Catalogue_item_supplier` where the
  module's own `humanize_resource_type/1` renders `Catalogue Item Supplier`.

- **`gettext("Edit")` had reached no catalogue at all** — renamed from
  `"Edit comment"` and never re-extracted, so `et`/`ru` rendered English.
  Invisible to a `.po`-vs-`.po` check by construction. Re-extracted, and the
  fuzzy entries `mix gettext.merge` guessed wrong (ignored at runtime, so they
  would have rendered English regardless) corrected by hand.

- **`create_comment/4` documents `:status` as server-side only.** An explicit
  `:status` overrides the moderation default, so a host forwarding raw user
  params lets a commenter skip the queue. Behaviour unchanged — dropping it
  from the cast is a breaking API change — but the hazard is now on record
  beside `:inserted_at` and `:allow_empty_content`.

- **`phx-disable-with`** added to Delete, Remove-resource-path and
  Reset-defaults.

### Added

- **A LiveView test harness, and the first tests to use it.** The module had
  no `Phoenix.LiveViewTest` anywhere: the approve/restore swap and the missing
  actor threading were both invisible to a suite that only tested the context
  functions, which were correct in isolation. Adds a test endpoint, router,
  layouts and a host page that embeds `CommentsComponent` the way a consuming
  app does, plus activity-log assertions. Note that `Activity.log/2` rescues
  `DBConnection.OwnershipError` to `:ok`, so these run under a shared sandbox
  or they would pass vacuously.

- Dependency lockfile refresh (no source changes).

## 0.4.4 - 2026-08-28

Comment forms get stable DOM ids so LiveView can recover them after a
disconnect (#40).

### Fixed

- **The composer, comment-edit, and decoration-edit `<.form>`s in
  `CommentsComponent` now render an `id`.** `<.form for={%{}}>` (used by all
  three) supplies no id of its own — only `for={@changeset}` does — so
  LiveView silently disabled form recovery for them: a comment half-typed
  when the socket dropped was lost on reconnect instead of restored. Surfaced
  as `Detected a form with phx-change but missing id` warnings in a host
  app's test suite. Each id is keyed to the component's own `@myself` plus
  what distinguishes the form (composer position/comment uuid, or comment
  uuid alone for edit/decoration) so multiple instances of this component,
  or multiple open comments, can't collide.

### Changed

- Dependency lockfile refresh (no source changes).

Comment edits broadcast like creates and deletes (#38).

### Fixed

- **`update_comment/3` now broadcasts `{:comments_updated, %{action: :updated}}`**
  on the resource's topic after a successful body or status write, the same
  message create/delete already send. A host rendering a preview or count of
  the resource's comments (the catalogue item form's supplier rows) kept the
  old text after an in-place edit until reload, and every other subscribed
  session did too. `broadcast: false` lets `delete_comment/2` keep sending
  `:deleted` exactly once. `CommentsComponent` also `send/2`s its host after
  a successful edit. `subscribe/2` and the README live-update example now
  list `:updated` alongside create/delete/reaction — the PR that introduced
  the event left those copy-paste sites on the old three-action set.

## 0.4.2 - 2026-08-17

Empty-content anchor comments for server-created threads (#37).

### Added

- **`create_comment/4` accepts `:allow_empty_content`** — a server-created
  anchor/topic comment whose visible text lives elsewhere (e.g. an
  annotation's own label rendered as the thread's decoration) can now skip
  the content-or-media requirement instead of duplicating that label into
  the comment body just to pass validation. Read directly off `attrs`
  before the changeset, the same pattern as `:inserted_at` — server-side
  callers only. Documented in `create_comment/4`'s doc and added integration
  coverage — the PR that introduced this shipped with neither.

## 0.4.1 - 2026-08-17

Comment backdating for server-created anchor comments, and a comment-card UI
rework (#36).

### Added

- **`create_comment/4` accepts `:inserted_at`** — a server-created anchor/topic
  comment (e.g. the thread a shape's discussion hangs under) can now carry the
  timestamp of the thing it anchors instead of the moment the thread was
  lazily instantiated by the first reply. Deliberately not part of the
  changeset `cast`, so no client form payload can drive it: only a real
  `DateTime` struct triggers the override, anything else (including a
  client-shaped JSON string) is silently ignored, and `updated_at` still
  records when the row was actually written. Added integration coverage —
  the PR that introduced this shipped with none.

### Changed

- **Comment card actions reworked.** A card at rest now shows author / body /
  date / reactions only. Edit and Delete move into a "…" dropdown at the top
  right, revealed on hover (`focus-within` keeps it visible for keyboard
  users). Reply moves to the bottom-right action row, hover-revealed ahead of
  the always-visible like/dislike buttons. The dropdown blurs itself on
  Edit/Delete click so a LiveView patch (which never moves focus) can't leave
  the menu hanging open over an edited or deleted card.

## 0.4.0 - 2026-08-11

Metadata-keyed reads and writes, a declared resource-handler contract, and the
translated sidebar labels.

### Added

- **Metadata-keyed reads** (#34). `list_comments/3` takes a `:metadata` map of
  keys that must match, and `:any` in place of a resource uuid to list across a
  whole resource type. `resource_uuid` is a UUID column and plenty of hosts key
  their comments on something that isn't one — a `(source, slug, chapter)`
  triple — so they mint a throwaway uuid and put the real key in `metadata`. The
  listing they actually want was not expressible, and they dropped to schemaless
  SQL against this package's own table to get it.

- **`update_metadata/2` and `merge_metadata/3`** (#34). Single atomic
  `metadata || patch` writes, so they cannot lose a concurrent writer's keys the
  way read-modify-write does. `merge_metadata/3` is the rename case — a host
  renames a slug and every comment carrying the old one has to follow. An empty
  match is refused rather than treated as "everything".

- **`count_replies/2`** (#34) — `parent_uuid => count` for a batch of parents in
  one grouped query, with a `0` entry for every uuid asked about, so a thread
  list renders uniformly without an N+1.

- **`PhoenixKitComments.ResourceHandler.callbacks/0` and `event_callbacks/0`**
  (#35), and the rationale for adopting the behaviour at all: dispatch is by
  `function_exported?/3`, so a misnamed or wrong-arity callback is
  indistinguishable from one you chose not to write — nothing fires and there is
  no error to find it by.

### Changed

- **Sidebar tab labels are translated** (#33). The admin and settings tabs
  declare `gettext_backend` and `gettext_domain`, which they need in order to
  resolve at all.

### Fixed

- **Estonian and Russian entries that carried another string's translation**
  (#33), and entries whose `fuzzy` flag meant Gettext ignored them at runtime
  and showed the English msgid instead. Two plural forms had also dropped their
  `%{action}` interpolation, so a bulk-action result read "5 comments" instead
  of "5 comments deleted".

- **`count_replies/2` reported zeros silently on a failed query.** "0 replies"
  on a thread that has replies is a plausible-looking wrong answer rather than an
  obviously broken one, and nothing anywhere distinguished it from a quiet
  thread. It now logs before degrading.

## 0.3.0 - 2026-08-10

### Changed

- **⚠️ Requires `phoenix_kit ~> 2.0`.** The core pin moved to `~> 2.0`, so this
  release no longer resolves against core 1.7.

  Core 2.0.0 squashes the migration chain into a single `V135` baseline and makes
  V135 the chain's floor: `mix ecto.migrate` now *refuses* on a database below it
  rather than migrating. Check `mix phoenix_kit.status` **before** upgrading. A
  host below V135 must install `phoenix_kit 1.7.236` — the migration bridge, the
  last release carrying the full pre-squash chain — migrate until the reported
  version is at least V135, and only then move to 2.0.

  This package does not call migration internals, so the change is the pin
  itself.

### Security

- **Stored XSS in every comment body (PR #31).** Bodies render with MDEx
  `unsafe: true`, which disables MDEx's escaping and makes whatever runs next
  the security boundary — that was six regexes over the rendered string, a
  blocklist over HTML. Two payloads went through untouched: `<script>alert(1)`
  with no closing tag (the pattern required a matching `</script>`) and
  `<a href=javascript:alert(1)>` (the pattern required the value to be quoted).
  Either executed for every reader of a thread **and again in the admin
  moderation list**, which renders the same component — so an unprivileged
  commenter ran script in an owner's authenticated session.

  Rendering now uses MDEx's `:sanitize` allow-list (ammonia), which drops
  unknown tags and every attribute outside the allowed set instead of matching
  against a pattern. MDEx's default list permits `style` on `div`, enough to
  lay an overlay over the moderation UI's own buttons, so that is stripped too.
  Ten payloads are pinned by tests.
- **`save_decoration` had no authorization check at all** — a logged-out
  visitor could rename any host record backed by a visible comment, and the
  `send_update` the host received was byte-identical to a legitimate one.
- **Admin reads were unguarded while every write was checked.** An admin
  *without* the `comments` permission could read every comment on the platform,
  commenter emails, and the Giphy API key as a form value.
- **`@enabled` gated only the template**, so writes landed on a disabled thread.
- **`save_edit` forwarded the decoration before checking permission**, so a
  refused request still committed half an edit.

### Fixed

- **Reaction counters were inflatable.** Dedup was a SELECT-then-INSERT with no
  unique index behind it — the index was dropped during the uuid-FK migration
  and never recreated, which also left the schemas' `unique_constraint` as dead
  code. Reactions now serialise on the parent comment row.
- **The counter drifted permanently once duplicates existed** — `delete_all`
  removes N rows while the decrement was hardcoded to 1.
- **A repeat click committed a write and reported nothing** — both paths remove
  the opposing reaction before deciding, and `after_reaction/3` skipped exactly
  those two atoms.

### Changed

- **⚠️ Breaking (small): `render_markdown/2` is now `render_markdown/1`,** and
  the `sanitize` attr is gone from `<.comment_markdown>`. There is no caller for
  whom skipping sanitisation of a user-authored body would be correct, and an
  opt-out is one `sanitize={false}` away from stored XSS on every reader. No
  sibling module in the umbrella calls this function.

## 0.2.15 — 2026-07-27

### Added

- **Comment editors open in the admin-configured default mode (PR #30).** Both
  the composer and the inline edit form pass the site-wide editor mode (set
  under Settings → Content Editor in core) to Leaf, instead of always opening in
  Leaf's `:hybrid` default.
- **Named-schema (`--prefix`) support at runtime (PR #29).** Every table-backed
  schema (`Comment`, `CommentLike`, `CommentDislike`, `CommentMedia`) compiles in
  `PhoenixKit.SchemaPrefix`, so on a prefixed install this module's queries
  target the named schema directly rather than relying on the DB role's
  `search_path`. No behaviour change for unprefixed installs. A conformance test
  scans `lib/` so future table-backed schemas can't silently skip the attribute.

### Changed

- **Moderation dashboard bulk-select moved client-side (PR #29).** Per-checkbox
  `phx-click` round-trips and the `selected_uuids` assign are replaced by core's
  `BulkSelect` components and the `BulkSelectScope` JS hook — selection lives in
  the browser and the server only learns the UUIDs when a toolbar button is
  clicked. Adds a header "select all" checkbox; `bulk_action` splits into
  `bulk_approve` / `bulk_hide` / `bulk_delete_comments`, all keeping the same
  authorization gate and the delete confirmation.

### Fixed

- **Comments component no longer crashes on the editor-mode lookup (post-merge
  review of PR #30).** The merged code called
  `PhoenixKit.Settings.get_editor_mode/0`, which does not exist in any
  phoenix_kit release the `~> 1.7.189` pin can resolve (latest is 1.7.213) —
  raising `UndefinedFunctionError` in `update/2` on **every** render of every
  comments embed. The lookup is now capability-probed and falls back to Leaf's
  `:hybrid` default on older cores, and starts honouring the setting
  automatically once core ships it.
- **Editor mode is normalized before it reaches Leaf.** Leaf's `:mode` clauses
  have no catch-all, so a string setting value (the shape settings round-trip
  as) or an unrecognised mode would raise `FunctionClauseError` inside Leaf.
  Values are now coerced to one of `:visual` / `:hybrid` / `:markdown` / `:html`,
  with test coverage pinning the contract.
- **Editor mode is read once per component lifetime** instead of on every
  `update/2` — Leaf only honours `:mode` on its first render, so the repeated
  settings lookup on each parent re-render / `send_update` was pure cost.

### Dependencies

- Bump the `phoenix_kit` floor to `~> 1.7.189` (provides `PhoenixKit.SchemaPrefix`).
- Drop the orphaned `:beamlab_ex_aws_sqs` entry from `mix.lock`, which made
  `mix deps.unlock --check-unused` (and therefore `mix precommit`) fail. No
  change to the resolved dependency set.

## 0.2.14 — 2026-07-10

### Changed

- **Settings page modernized (`Web.Settings`).** The five stacked cards collapse
  into a single card with lightweight in-card section headers (new
  `settings_section_header/1` component — a local copy of core's
  `FormSection.section_header/1` so the package renders identically without
  waiting on a core release). Toggles and inputs move to daisyUI label patterns,
  and the **Reset to Defaults** button gains a `data-confirm` prompt since it
  wipes moderation, limits, Giphy, and attachment settings.
- **Resource resolution delegated to core `PhoenixKit.ResourceLinks`.**
  `PhoenixKitComments` drops its own ~170-line handler registry and
  path-template engine and `defdelegate`s `get_resource_path_templates/0`,
  `update_resource_path_templates/1`, and `resolve_resource_context/1` (plus the
  notification-callback dispatch) to core. The comments moderation admin and the
  Activity feed now resolve deep-links through one shared resolver, off one set
  of handlers and the shared `comment_resource_paths` templates. Behaviour is
  preserved — same return shape, same default handlers (`post`/`file`/`user`),
  same template fallback — with `integration` and module-declared handlers added
  for free.

### Added

- **Full gettext coverage for the settings page.** Every user-facing string on
  `Web.Settings` (template + flash messages) is now wrapped in
  `gettext`/`ngettext` against the module's own `PhoenixKitComments.Gettext`
  backend, and the `default.pot` + `en`/`et`/`ru` catalogs are extended and
  fully translated to Russian and Estonian.

### Dependencies

- Bump `phoenix_kit` to `1.7.181` (provides `PhoenixKit.ResourceLinks`).

## 0.2.13 — 2026-06-25

### Added

- **Russian and Estonian translations for the comments UI.** The comment
  moderation dashboard (`Web.Index`) and the embeddable comment LiveComponent
  (`Web.CommentsComponent`) now ship a dedicated `PhoenixKitComments.Gettext`
  backend with its own `priv/gettext` catalogs, fully translated to `ru` and
  `et` (English remains the source). The strings follow the host's global locale
  automatically — no extra wiring — so a Russian- or Estonian-locale session
  sees those screens in that language; any other locale falls back to English.
  The catalogs now ship with the package (`priv` added to the Hex `files` list).

### Fixed

- **`mix dialyzer` no longer fails on the Russian plural catalog.** The new
  gettext backend's generated code passes an opaque `%Expo.PluralForms{}` (the
  `ru` `nplurals=3` plural form) to `Gettext.Plural.plural/2`, which Dialyzer
  reported as an opaqueness violation and broke the `quality.ci` / `precommit`
  gate. Added a targeted `.dialyzer_ignore.exs` filter (the value is correct at
  runtime; the suite exercises it).

## 0.2.12 — 2026-06-24

### Added

- **User comments link to the user's admin page.** Registers
  `PhoenixKit.Users.CommentResources` as the `"user"` resource handler (gated on
  the module being present in `phoenix_kit` core, alongside the existing
  `"post"`/`"file"` handlers). A comment attached to a user
  (`resource_type: "user"`) now resolves to that user's display name and
  `/admin/users/view/:uuid` detail page, with their avatar as the chip
  thumbnail, instead of rendering a bare uuid in the moderation dashboard.
  Gracefully no-ops on older core versions that don't ship the module.

### Changed

- **Friendlier no-handler fallback resource chip.** When a comment's
  `resource_type` has neither a registered handler nor a host-configured path
  template, the moderation-dashboard chip now renders a tag icon, a humanized
  type label (`"test_page"` → `"Test page"`), and a short uuid, with a
  `"<type>: <uuid>"` tooltip — instead of a raw type badge plus a bare uuid.

## 0.2.11 — 2026-06-17

### Changed

- **Dropped the direct `mdex` dependency.** `phoenix_kit` core now declares
  `mdex` directly, so comments no longer needs its own dep —
  `lib/phoenix_kit_comments/web/markdown.ex` calls `MDEx` and resolves it
  transitively through `phoenix_kit`, keeping a single shared version across all
  modules and eliminating version-mismatch risk. Mirrors the existing `leaf`
  arrangement.

## 0.2.10 — 2026-06-17

### Added

- **Comments admin moderation overhaul.** Title/subtitle moved into the top
  navbar (matching the media admin), so they collapse cleanly on mobile and
  free up vertical space; an Actions tile (Settings shortcut) joined the stats
  row; the toolbar gained a filtered count and a clear-X on the search field.
- **Resource chips with thumbnails.** Each comment shows a clickable chip for
  the resource it belongs to (with an image thumbnail where available), in both
  the table and the grid/card view. File comments link straight to their media,
  deep-linking to the corresponding Etcher shape when one exists.
- **Reply navigation.** A reply can jump to the original comment it answers by
  filtering the list to that comment's uuid (entered into the search box) — no
  modal.
- **Status-aware row actions** in a `…` dropdown that matches the users table:
  deleted comments offer Restore only; Status now sits next to Actions.
- **Long-comment handling.** Admin previews truncate to one line with a
  "Read more ›" cue and open the full, markdown-rendered comment in a modal. In
  the public `CommentsComponent`, long comments collapse behind a YouTube-style
  "Read more" / "Show less" toggle.

### Changed

- **Comment markdown now renders with MDEx (comrak) instead of Earmark** on
  display, in both the public component and the admin grid/card view. Comments
  are authored as markdown in the Leaf composer, which already renders with
  MDEx; using the same engine and `render` options (`hardbreaks`, `unsafe`) on
  display makes the rendered comment match what was typed. Output still passes
  through core's `HtmlSanitizer`, so XSS protection is unchanged; block spacing
  is restored via an explicit `.pk-comment-md` stylesheet (no typography plugin
  required). Adds `{:mdex, "~> 0.13"}` as a direct dependency (dropped again in
  0.2.11 once `phoenix_kit` core began providing it transitively).
- **i18n sweep** of the comments admin — all user-facing strings now go through
  `gettext`.

### Fixed

- **Reply indicator no longer crashes on media-only parents.** The
  `/admin/comments` "— Re: …" reply label sliced `parent.content` directly, but a
  comment can have blank content when it carries only a GIF or attachment — so a
  reply to such a comment raised `String.slice(nil, _)` and crashed the
  moderation page. Blank parents now show a `[no text]` placeholder.
- **Unified the comment-markdown styles.** The public `CommentsComponent` shipped
  its own inline `.pk-comment-md` `<style>` copy that had drifted from the shared
  `comment_markdown_styles/1` helper the admin uses (different paragraph/heading
  spacing). The component now renders the shared helper, so public and admin
  render identical markdown from a single source of truth.
- **Media-only comments are no longer invisible in the admin.** A GIF- or
  attachment-only comment (blank text) used to render an empty preview row and an
  empty full-comment modal. The list now shows a "GIF" / "Attachment" placeholder,
  and the modal renders the GIF and an attachment count.
- **Resource-chip thumbnails dropped the inline `onerror` handler** in favour of
  a CSS background image, so a missing thumbnail degrades gracefully without inline
  JS (consistent with the `window.PhoenixKitHooks` convention and strict CSPs).
- **Resource chips link correctly to host/external pages.** Non-prefixed resource
  paths (host controller pages or external URLs) now use a plain `href` instead of
  LiveView `navigate`, which only works between LiveViews in the session.
- **Keyboard access for the admin comment preview.** The clickable one-line
  preview is now a focusable `role="button"` that opens the full-comment modal on
  Enter.
- **Pagination links** no longer carry empty `search=`/`resource_type=`/`status=`
  query params; they reuse `build_url_params/2`, which strips blanks.
- **Editing a comment to empty text now works when it has a GIF or attachment.**
  The composer's `save_edit` rejected blank content unconditionally; it now allows
  it for GIF/attachment-only comments (which the changeset already considers valid),
  and only blocks a truly empty edit.
- **Admin grid/card view shows the status as a badge** (matching the table column)
  instead of a bare string.

## 0.2.9 — 2026-06-16

### Added

- **Reaction resource-handler callbacks** so hosts can surface "X liked your
  comment" notifications, symmetric with the existing
  `on_comment_created/3` / `on_comment_deleted/3` pair. `like_comment/2`,
  `unlike_comment/2`, `dislike_comment/2`, and `undislike_comment/2` now
  dispatch (best-effort, after the existing PubSub broadcast) to the registered
  resource handler's optional callback:
  - `on_comment_liked/3`, `on_comment_unliked/3`, `on_comment_disliked/3`,
    `on_comment_undisliked/3`
  - Third arg is a `%{comment: %Comment{}, liker_uuid: binary}` payload (the
    comment row carries the author, not the reacting user). The map shape keeps
    the existing 3-arity handler contract and stays extensible.
  - Each callback is optional (`function_exported?/3` guard) and fires only when
    the reaction state actually changed — never on `:already_liked` no-ops or
    `{:error, _}` results. Self-action skipping is left to the host. Purely
    additive: existing handlers are unaffected.

### Changed

- Reaction broadcasts and resource-handler callbacks now share a single comment
  lookup instead of two, restoring the original one-query cost per reaction
  toggle. No-op results (`:already_liked`, `:already_disliked`, errors) issue
  zero extra reads, and the post-commit side-effect is fully rescue-wrapped so a
  transient read failure cannot fail an already-committed reaction.
- Removed `leaf` as a direct dependency. PhoenixKit already requires `leaf`, so
  the package remains available transitively; the comments module still detects
  its presence at runtime and falls back to a plain `<textarea>` when it is
  absent or not wired by the host.

## 0.2.8 — 2026-06-09

### Added

- **Cross-session live updates over `Phoenix.PubSub`** (#20). Comment create,
  delete, and reaction changes now broadcast `{:comments_updated, %{resource_type,
  resource_uuid, action}}` (`action` is `:created | :deleted | :reaction`) on a
  per-resource topic. Hosts subscribe with `PhoenixKitComments.subscribe/2` (and
  `unsubscribe/2`) so other connected users — count badges, open threads — update
  without a reload. The payload mirrors the existing self-message the component
  sends its own host, so there's one message contract for local and remote
  updates. Broadcasts are best-effort and never break the write path; the PubSub
  server is resolved via `PhoenixKit.PubSubHelper`.
- **Batch comment counting** (#19). `count_comments/3` now accepts a **list** of
  `resource_uuid`s and returns a `uuid => count` map from a single grouped query
  (with a `0` entry for every requested uuid), avoiding the N+1 a host hit when
  rendering one count badge per row. Honors the same `:status` / `:include_deleted`
  options as the scalar form.

### Changed

- **Rich-text editor is now opt-out** (#18). The Leaf editor requires the host to
  register Leaf's JS hook; when it's missing the composer silently hangs on its
  loading text. Hosts can now fall back to the always-working plain `<textarea>`
  via the new `comments_rich_text` setting (default `true`) or a `rich_text`
  attr on `CommentsComponent`. Added an admin settings toggle and a "JavaScript
  wiring" + troubleshooting section to the README documenting which hooks the
  host must register.

## 0.2.7 — 2026-06-08

### Added

- Comment bodies now render their markdown (authored in the Leaf editor) to
  sanitized HTML on display via core's `<.markdown>` component (Earmark +
  `HtmlSanitizer`), so bold / italics / lists / quotes / links / code show
  formatted instead of as raw markdown. Previously the raw content string was
  shown verbatim.
- Scoped CSS (`.pk-comment-md`) restores list / blockquote / heading / code
  styling that Tailwind's preflight resets, without depending on the
  `@tailwindcss/typography` (`prose`) plugin being present in the host — so
  lists render with bullets/numbers even where prose isn't configured. Inline
  `` `code` `` gets a chip background, fenced `<pre>` blocks get a backdrop, and
  links render in the theme primary color so they're distinguishable from
  emphasized text.

### Changed

- `leaf` is now a required dependency at `~> 0.2.22` (was `optional: true`,
  `~> 0.2`). The comment composer is built on the Leaf editor, and phoenix_kit
  core already hard-depends on leaf, so it's always present wherever comments
  runs — the optional declaration described an unreachable leaf-free build. The
  `0.2.22` minimum pulls in Leaf's markdown-link round-trip fix (editing a
  comment with a link no longer doubles it into `[[label](url)](url)`). The
  `leaf_available?/0` textarea fallback stays as defensive code.

### Fixed

- `CommentsComponent` no longer flips to "Sign in to post a comment" for a
  logged-in user on a partial `send_update`. `can_post?` was derived from
  the incoming `assigns[:current_user]` (nil on any update that omits it,
  e.g. a parent poking `loaded?: false` to refresh the thread — as
  PhoenixKit's MediaCanvasViewer does when an annotation is drawn). It now
  reads the resolved socket value (kept across updates by `assign_new`),
  so the composer stays available.

## 0.2.6 — 2026-06-07

### Features

- New `PhoenixKitComments.Embed` macro. A host LiveView embedding
  `CommentsComponent` must forward the composer's rich-text (Leaf)
  `{:leaf_changed, …}` process message into
  `CommentsComponent.forward_leaf_event/2`, or the editor's content never
  reaches the component and "Post comment" silently no-ops. `use
  PhoenixKitComments.Embed` wires that forward as an `on_mount`
  `attach_hook(:handle_info)` lifecycle hook, so it composes with a host that
  already defines its own `handle_info` (no clause-grouping clash, no
  clobbering). For hosts that hard-depend on `phoenix_kit_comments`;
  soft-dependency hosts resolve `forward_leaf_event/2` at runtime instead (see
  the moduledoc).

### Changed

- Bumped dependencies (`mix.lock`).

## 0.2.5 — 2026-05-29

First Hex release since 0.2.1; bundles the unreleased 0.2.2–0.2.4 work
below plus the fixes and cleanup in this entry.

### Fixed

- Likes/dislikes no longer crash. `insert_reaction/2` had been switched to
  `insert_all` with `on_conflict: :nothing,
  conflict_target: [:comment_uuid, :user_uuid]`, but no composite unique
  index exists on those columns (the original `UNIQUE(comment_id,
  user_id)` was dropped with the integer `user_id` column during the
  uuid-FK migration and never recreated on `user_uuid`). That made every
  like/dislike raise a Postgrex "no unique or exclusion constraint
  matching the ON CONFLICT specification" error. Restored the
  `exists?`-precheck + changeset insert, which doesn't depend on the
  missing index.

### Changed

- Reaction highlight state (`liked_comment_uuids` /
  `disliked_comment_uuids`) is now reloaded only when comments reload or
  the viewer / `show_likes` change, instead of on every `update/2` —
  removing two redundant queries per parent re-render.
- The inline reply composer is no longer a feature-poor duplicate of the
  top/bottom composer. Both now share one `composer_form/1`, so replies
  gain the GIF picker, audio recorder, and full attach menu, and the form
  markup / translations live in a single place.
- Wrapped the remaining user-facing strings in the edit and reply forms
  in `gettext` (they had been missed in the gettext sweep).

## 0.2.4 — 2026-05-29

### Features

- Header is now configurable via three optional, backward-compatible
  assigns (defaults reproduce current behavior exactly):
  - `show_title` (default `true`) — when `false`, the
    "{title} ({count})" header line is not rendered.
  - `collapsible` (default `false`) — turns the header into a
    disclosure toggle (chevron + `aria-expanded`/`aria-controls`) that
    collapses/expands the whole body. Collapse state is ephemeral
    (in-memory, resets on remount).
  - `initial_collapsed` (default `false`) — starting collapse state when
    `collapsible`; host-customizable.
  Note: the collapse chevron lives in the header, so `collapsible` has
  no visible toggle when `show_title: false` (the thread stays per
  `initial_collapsed`).
- `composer_position` (default `:top`) — render the "Write comment"
  composer at `:top`, `:bottom`, or `:both`. Bottom is off by default.
  Internally the composer's open state is now position-aware
  (`composer_open_at`), so `:both` never mounts two Leaf editors or two
  upload inputs — only the opened position shows the form; the other
  stays a button.

## 0.2.3 — 2026-05-29

### Changed

- Comment card layout restructured to a strict vertical stack
  (avatar + email → decoration label → body → date → actions) so the
  card reads correctly in narrow embed containers (media sidebar,
  MediaDetail panel) instead of truncating the email under the action
  buttons.
- Action buttons (like / dislike / reply / edit / delete) are now
  right-aligned in their footer row.
- Decoration label (annotation title) now renders at the comment body's
  size, bold (`text-base font-bold`) — and gets top spacing so it reads
  as a peer title rather than a cramped sub-heading.
- Image attachments fill the comment width (`w-full max-h-96
  object-contain`) instead of being capped at `max-w-xs`.
- Bump leaf 0.2.13 → 0.2.21.

### Merged

- Integrated upstream `main` (gettext sweep + `precheck_create` upload
  refactor) with the local Leaf-editor, decoration-registry, inline-reply,
  reaction, and composer-toggle work.

## 0.2.2 — 2026-05-14

### Fixed

- Complete gettext/i18n coverage for `CommentsComponent` flash messages,
  error helpers, upload labels, video/audio fallback text, and accessibility
  attributes (`alt`, `aria-label`).
- Version sync between `mix.exs`, `version/0`, and test assertion.
- Precommit cleanliness: removed stale self-referential `phoenix_kit_comments`
  from `mix.lock`, formatted `mix.exs`.

## 0.2.1 — 2026-05-12

### Features

- Rendered comments now carry `data-comment-uuid` and (when present)
  `data-annotation-uuid` on the outer wrapper, letting sibling components
  on the host page correlate DOM nodes with comment + linked-resource
  uuids without reaching into render internals.
  `data-annotation-uuid` is sourced from `metadata["annotation_uuid"]`
  and omitted when nil.

## 0.2.0 — 2026-05-11

### Features

- **Comment attachments**: comments can now carry images, video, audio, and
  miscellaneous file uploads alongside text or a Giphy GIF. Attachments
  flow through the parent `PhoenixKit.Modules.Storage` stack (multi-bucket
  redundancy, variant generation) and link to comments via a new
  `phoenix_kit_comment_media` junction table.
- **In-browser voice recording**: a microphone button on the comment form
  records via `MediaRecorder` (webm/opus) and submits the result through
  the same upload queue as drag-and-drop attachments. Recordings are
  audio attachments — no separate code path.
- Three new admin settings under `/admin/settings/comments` →
  "Attachments":
  - `comments_attachments_enabled` (master toggle, default off)
  - `comments_max_attachments` (per-comment cap, 1–10, default 4)
  - `comments_attachment_max_size_mb` (per-file size cap, 1–500,
    clamped against the global `storage_max_upload_size_mb`)
- `create_comment/4` accepts a new `:attachment_file_uuids` key — a list
  of `PhoenixKit.Modules.Storage.File` UUIDs to attach in display order.
  Insert + attaches run in one transaction.
- New public context fns: `attach_media/3`, `detach_media/2`,
  `detach_media_by_uuid/1`, `list_comment_media/2`,
  `attachments_enabled?/0`, `get_max_attachments/0`,
  `get_max_attachment_size_mb/0`.
- Comment validity rule generalized to "content **OR** Giphy **OR**
  attachments". The Comment schema gains a virtual `:has_attachments?`
  field set by the orchestrator at insert time.

### Migration

- Requires the new `phoenix_kit_comment_media` table introduced in
  PhoenixKit migration V113. Run `mix ecto.migrate` after bumping the
  parent `phoenix_kit` dep.

## 0.1.5 — 2026-04-17

### Features

- Optional Giphy integration for the comment form. Users can post text-only,
  GIF-only, or text + GIF comments via a floating Giphy picker; the selected GIF
  is stored on `comment.metadata["giphy"]` and rendered inline with the comment.
- New admin settings under `/admin/settings/comments` → "Giphy Integration":
  enable toggle, API key (stored in DB), and content rating filter (G/PG/PG-13/R).
- `:form_extras` slot on `CommentsComponent` — parent projects can inject their
  own inputs into the new-comment form and any `name="metadata[<key>]"` values
  are merged into `comment.metadata` on submit (the `"giphy"` key is reserved).
- Character counter and Cancel button added to the top-level comment form.
- Responsive mobile overhaul of the entire comments component (down to ~320px):
  card `overflow-hidden`, wrapping header, `break-words` content,
  container-scaled GIFs, and a mobile bottom-sheet variant of the picker.

### Breaking

- `Comment.changeset/2` no longer requires `:content`; either `content` or a GIF
  attachment in `metadata["giphy"]` is accepted. Downstream consumers that built
  their own changeset relying on the `content can't be blank` error should check
  the new validation path.

### Dependencies

- Add `giphy_api ~> 0.1.1`. The API key is passed per-call via the library's
  `:api_key` option, so no global `Application.put_env/3` write happens on each
  search. Empty keys short-circuit before any HTTP call.

## 0.1.4 — 2026-04-12

### Fixed

- Add routing anti-pattern warning to AGENTS.md.

## 0.1.3 — 2026-04-02

### Improvements

- Migrate select elements to daisyUI 5 label wrapper pattern and remove deprecated
  `select-bordered` class.
- Mobile-responsive admin filter bar with separate mobile/desktop layouts.

## 0.1.2 — 2026-03-31

### Features

- Truncate long metadata values in display titles — individual values capped at 15 characters
  with `...` suffix to keep titles compact.
- Mobile-responsive settings page — table switches to stacked card view on small screens, toggles
  and buttons stack vertically, overflow prevention throughout.
- Client-side badge coloring — metadata field badges now highlight based on the currently focused
  input via the JS hook instead of server-side rendering.
- Display title shown in mobile card view on comments admin page when a display template is
  configured for the resource type.

## 0.1.1 — 2026-03-31

### Features

- Add `:prefix` placeholder for resource path templates — paths no longer auto-prefix with
  `Routes.path()`; include `:prefix` in your template to get the site URL prefix.
- Add configurable display title templates for resource types — show meaningful names instead of
  truncated UUIDs in the admin comment list.
- Add inline editing for resource link patterns in settings (edit button, save/cancel).
- Add inline comment content editing in CommentsComponent (edit button, save/cancel).
- Add clickable metadata field badges with live color updates — green when used in the template,
  gray when unused. Clicking inserts the placeholder at cursor position.
- Add `list_metadata_keys_by_type/0` — queries distinct JSONB metadata keys per resource type
  for display in settings.

### Bug Fixes

- Fix placeholder collision — `:metadata.prefix` and `:metadata.uuid` were corrupted by naive
  substring replacement. Metadata placeholders are now resolved first.
- Fix event listener accumulation in InsertAtCursor JS hook — listeners were re-added on every
  LiveView patch without cleanup. Now uses `AbortController` for proper teardown.
- Fix XSS vector in InsertAtCursor hook — replaced `querySelector` built from input name string
  with direct element reference.
- Fix missing server-side content validation on comment edits — now enforces empty check and
  configurable `comments_max_length` setting (previously only enforced on creation).
- Fix edit/reply state collision in CommentsComponent — entering edit mode now clears reply state
  and vice versa.
- Fix `editing_path_value` not cleared after saving resource path edit.
- Fix draft state (`draft_paths`/`draft_titles`) not cleaned up after adding unconfigured type.
- Add `Logger.warning` to `list_metadata_keys_by_type/0` rescue block instead of silently
  swallowing errors.
- Fix nested forms in settings page — Resource Link Patterns card was rendered inside the main
  settings `<form>`, producing invalid HTML. Moved outside the form.
- Fix stale assigns after adding/removing resource path templates — `unconfigured_types` now
  stays in sync without requiring a page refresh.
- Add path template input validation — templates must start with `/` or `:prefix` and cannot
  contain `://`, preventing XSS via `javascript:` URIs and open redirects.
- Add `Logger.warning` to rescue blocks in `count_comments_by_type/0` and
  `get_resource_path_templates/0` instead of silently swallowing errors.

### Improvements

- Deduplicate resource path add/save logic into shared `save_resource_config/5`.
- Make `extract_path/1` and `extract_title/1` private (only used within settings module).
- Resource path table uses `table-fixed` with `break-all` to handle long templates.

## 0.1.0 — 2026-03-27

### Features

- Initial release — polymorphic comments module extracted from PhoenixKit.
- Resource-agnostic design via `(resource_type, resource_uuid)` tuples with no FK constraints.
- Unlimited self-referencing comment threading with configurable max depth.
- Like/dislike system with denormalized counters and transactional safety.
- Moderation workflow: pending, published, hidden, deleted statuses with bulk operations.
- Admin UI: paginated comment list with search, status filters, and resource type grouping.
- Settings UI: toggles for enable/moderation, configurable max depth and max length.
- Resource handler callbacks for `on_comment_created/3` and `on_comment_deleted/3`.
- Resource resolution system with handler-based and path-template-based fallbacks.
- ILIKE search with proper wildcard escaping.
- Soft delete preserving comment tree structure.
