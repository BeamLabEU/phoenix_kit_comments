defmodule PhoenixKitComments.Web.Index do
  @moduledoc """
  LiveView for comment moderation admin page.

  Provides cross-resource comment management with filtering, search,
  pagination, and bulk actions.

  ## Who sees what

  The base `comments` key opens the page; what it lists is
  `PhoenixKitComments.moderation_scope/1`: every comment for a
  `comments.moderate_all` holder, otherwise only comments on records a
  resource handler's `moderatable_resources/2` says the viewer manages. The
  rule is part of every query (list, count, stats, type filter), and every
  event that takes a uuid re-reads the row through the same rule, so a
  crafted uuid answers like a missing one. A reply's parent snippet is shown
  only when the parent passes the rule too, and authors' emails only to
  `comments.moderate_all` holders.

  ## Route

  Mounted at `{prefix}/admin/comments`.
  """

  use PhoenixKitWeb, :live_view
  # Rebind gettext macros to the comments module's own catalogs (priv/gettext).
  use Gettext, backend: PhoenixKitComments.Gettext

  import PhoenixKitComments.Web.Markdown, only: [comment_markdown: 1, comment_markdown_styles: 1]

  require Logger

  alias PhoenixKit.Settings
  alias PhoenixKit.Users.Auth.User
  alias PhoenixKit.Utils.Routes
  alias PhoenixKitComments.Comment
  alias PhoenixKitComments.Web.CommentsComponent
  alias PhoenixKitWeb.Actor

  @impl true
  # Reads are gated here, not only writes.
  #
  # Core's admin routes are pipelined through `:phoenix_kit_ensure_admin`
  # only; the `permission: "comments"` on the tab controls sidebar
  # VISIBILITY, not access. So every mutation called `check_authorization/1`
  # and correctly answered "Not authorized", while `mount/3`,
  # `handle_params/3` and `view_comment` handed an admin without the
  # comments permission the whole platform's comments — bodies, commenter
  # emails, and on the settings page the Giphy API key in a form value.
  # That every write was gated is what shows the read side was meant to be.
  def mount(_params, _session, socket) do
    case check_authorization(socket) do
      :ok ->
        do_mount(socket)

      {:error, :unauthorized} ->
        {:ok,
         socket
         |> put_flash(:error, gettext("You do not have access to comments."))
         |> push_navigate(to: Routes.path("/admin"))}
    end
  end

  defp do_mount(socket) do
    if PhoenixKitComments.enabled?() do
      socket =
        socket
        |> assign(:page_title, gettext("Comments"))
        |> assign(:page_subtitle, gettext("Moderate comments across all content"))
        |> assign(:project_title, "")
        |> assign(:comments, [])
        |> assign(:total, 0)
        |> assign(:total_pages, 1)
        |> assign(:resource_context, %{})
        |> assign(:viewing_comment, nil)
        |> assign(:stats, empty_stats())
        |> assign(:resource_types, [])
        |> assign(:scoped, true)
        |> assign(:can_change_settings, false)
        |> assign(:show_emails, false)
        |> assign(:date_settings, date_settings())
        |> assign_filter_defaults()
        |> maybe_load_dashboard_data()

      {:ok, socket}
    else
      {:ok,
       socket
       |> put_flash(:error, gettext("Comments module is not enabled"))
       |> push_navigate(to: Routes.path("/admin"))}
    end
  end

  @impl true
  def handle_params(params, _url, socket) do
    socket = apply_params(socket, params)
    socket = if connected?(socket), do: refresh(socket, moderation_rule(socket)), else: socket
    {:noreply, socket}
  end

  # Core calls this before halting its scope-refresh hook. Rebuild every
  # scope-dependent read, including the modal, when grants or active roles change.
  @doc false
  def phoenix_kit_scope_changed(socket) do
    refresh(socket, moderation_rule(socket))
  end

  @impl true
  def handle_event("filter", params, socket) do
    # Only the keys the URL carries, and only strings. A crafted
    # `filter[status][x]=1` (or a `search[query]` map) went straight into
    # `URI.encode_query/1` and the list query, and either raised.
    combined_params =
      %{"page" => "1"}
      |> maybe_put("search", search_query(params["search"]))
      |> Map.merge(
        params["filter"]
        |> string_params(["resource_type", "status"])
      )

    new_params = build_url_params(socket.assigns, combined_params)
    {:noreply, push_patch(socket, to: Routes.path("/admin/comments?#{new_params}"))}
  end

  @impl true
  def handle_event("clear_filters", _params, socket) do
    {:noreply, push_patch(socket, to: Routes.path("/admin/comments"))}
  end

  # Clear only the search (keep the resource-type / status filters).
  @impl true
  def handle_event("clear_search", _params, socket) do
    new_params = build_url_params(socket.assigns, %{"page" => "1", "search" => ""})
    {:noreply, push_patch(socket, to: Routes.path("/admin/comments?#{new_params}"))}
  end

  # Open / close the full-comment modal (the list view only shows a truncated
  # preview; this shows the whole comment in formatted prose).
  @impl true
  def handle_event("view_comment", params, socket) do
    # The only read event that skipped the check every write performs. Mount
    # now gates the page, but this stays: it reads an ARBITRARY comment by
    # uuid, so it is the one handler where "already on the page" is not the
    # same as "may see this row".
    #
    # Read through the viewer's moderation rule: a uuid outside it opens
    # nothing, exactly like a uuid that does not exist.
    #
    # `params["uuid"]`, not a `%{"uuid" => uuid}` head: a payload without the
    # key had no clause to match and took the page down. A missing or
    # malformed uuid opens nothing, like one that does not exist.
    authorized(socket, fn ->
      rule = moderation_rule(socket)

      comment =
        PhoenixKitComments.get_comment_for_moderation(params["uuid"], rule,
          preload: [:user, media: :file]
        )

      {:noreply,
       socket
       |> assign(:viewing_comment, comment)
       |> assign(:resource_context, modal_context(socket.assigns.resource_context, comment))}
    end)
  end

  # A moderator takes one attachment off a comment (the comment stays). Only
  # from the modal, on a comment inside the viewer's moderation rule, read
  # fresh: the same check every other moderation write makes. Without it a
  # file shown in any comment could never leave the media library: the
  # removal guard counts every attachment row, and deleting the comment is a
  # soft delete that keeps them.
  @impl true
  def handle_event("detach_attachment", params, socket) do
    rule = moderation_rule(socket)

    with :ok <- check_authorization(socket),
         %Comment{} = comment <-
           PhoenixKitComments.get_comment_for_moderation(params["uuid"], rule),
         {:ok, _media} <-
           PhoenixKitComments.detach_comment_media(comment, params["file"], Actor.opts(socket)) do
      # The list refreshes behind the modal, which STAYS OPEN on the comment,
      # reloaded without the file: freeing several of a comment's files is one
      # visit, not one modal opening per file. refresh/2 closes the modal
      # (load_comments/3 nils :viewing_comment), so it runs first with
      # `close_modal: false` and the fresh read is assigned after it — the old
      # order reloaded and then wiped its own result in the same pipeline. A
      # crafted event that did not come from the modal opens nothing:
      # reload_viewing_comment/3 keeps its "only if that modal is open" guard.
      {:noreply,
       socket
       |> refresh(rule, close_modal: false)
       |> reload_viewing_comment(comment.uuid, rule)
       |> put_flash(:info, gettext("Attachment removed from the comment"))}
    else
      {:error, :unauthorized} ->
        {:noreply, put_flash(socket, :error, gettext("Not authorized"))}

      nil ->
        {:noreply, put_flash(socket, :error, gettext("Comment not found"))}

      {:error, :only_content} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           gettext(
             "This attachment is all the comment shows. Delete the comment first, then remove the attachment."
           )
         )}

      {:error, _reason} ->
        {:noreply,
         socket
         |> reload_viewing_comment(params["uuid"], rule)
         |> put_flash(:error, gettext("Could not remove this attachment"))}
    end
  end

  # The one-step way out when the attachment is all the comment shows: the
  # comment is deleted (a soft delete, as the Delete action), and then the
  # file is taken off it, so the file can leave the media library. Without
  # this the moderator had to close the modal, delete the comment, open it
  # again and only then remove the attachment.
  @impl true
  def handle_event("delete_and_detach_attachment", params, socket) do
    rule = moderation_rule(socket)

    with :ok <- check_authorization(socket),
         %Comment{} = comment <-
           PhoenixKitComments.get_comment_for_moderation(params["uuid"], rule),
         :ok <- delete_unless_deleted(comment, Actor.opts(socket)),
         {:ok, _media} <-
           PhoenixKitComments.detach_comment_media(comment, params["file"], Actor.opts(socket)) do
      {:noreply,
       socket
       |> refresh(rule, close_modal: false)
       |> reload_viewing_comment(comment.uuid, rule)
       |> put_flash(:info, gettext("Comment deleted and attachment removed"))}
    else
      {:error, :unauthorized} ->
        {:noreply, put_flash(socket, :error, gettext("Not authorized"))}

      nil ->
        {:noreply, put_flash(socket, :error, gettext("Comment not found"))}

      {:error, _reason} ->
        {:noreply,
         socket
         |> refresh(rule, close_modal: false)
         |> reload_viewing_comment(params["uuid"], rule)
         |> put_flash(:error, gettext("Could not remove this attachment"))}
    end
  end

  @impl true
  def handle_event("close_comment", _params, socket) do
    {:noreply, assign(socket, :viewing_comment, nil)}
  end

  @impl true
  def handle_event("approve", params, socket) do
    moderate(socket, params["uuid"], &PhoenixKitComments.approve_comment/2,
      ok: gettext("Comment approved"),
      error: gettext("Could not approve this comment")
    )
  end

  @impl true
  def handle_event("hide", params, socket) do
    moderate(socket, params["uuid"], &PhoenixKitComments.hide_comment/2,
      ok: gettext("Comment hidden"),
      error: gettext("Could not hide this comment")
    )
  end

  @impl true
  def handle_event("delete", params, socket) do
    moderate(socket, params["uuid"], &PhoenixKitComments.delete_comment/2,
      ok: gettext("Comment deleted"),
      error: gettext("Could not delete this comment")
    )
  end

  # Revert a soft-deletion. Restoring publishes only where publishing is the
  # default: with moderation ON the comment goes back to the queue rather than
  # straight onto the page, because "undo a delete" must not also mean
  # "approve" something that was never approved. That is `restore_comment/2`'s
  # whole job — this handler called `approve_comment/2` instead, which
  # publishes unconditionally, so it re-introduced exactly the bug
  # `restore_comment/2` exists to prevent (and, symmetrically, Approve called
  # `restore_comment/2` and did nothing at all under moderation).
  @impl true
  def handle_event("restore", params, socket) do
    moderate(socket, params["uuid"], &PhoenixKitComments.restore_comment/2,
      ok: gettext("Comment restored"),
      error: gettext("Could not restore this comment")
    )
  end

  # The three bulk buttons differ only in the action. A payload whose
  # `uuids` is missing or not a list answers "No comments selected" instead
  # of matching no clause; non-string entries are dropped like unknown uuids.
  @bulk_events %{
    "bulk_approve" => "approve",
    "bulk_hide" => "hide",
    "bulk_delete_comments" => "delete"
  }

  @impl true
  def handle_event(event, params, socket) when is_map_key(@bulk_events, event) do
    authorized(socket, fn ->
      do_bulk_action(Map.fetch!(@bulk_events, event), bulk_uuids(params), socket)
    end)
  end

  defp bulk_uuids(%{"uuids" => uuids}) when is_list(uuids),
    do: uuids |> Enum.filter(&is_binary/1) |> Enum.uniq()

  defp bulk_uuids(_params), do: []

  defp do_bulk_action(action, uuids, socket) do
    if uuids == [] do
      {:noreply, put_flash(socket, :error, gettext("No comments selected"))}
    else
      # A fresh rule: the bulk context functions drop any uuid outside it,
      # exactly as they drop one that does not exist.
      rule = moderation_rule(socket)
      opts = Keyword.put(Actor.opts(socket), :moderation, rule)

      # Each bulk action goes through the SAME context function as its
      # single-row menu item. Writing the status directly (the old
      # `bulk_update_status(uuids, "published")`) skipped the moderation
      # semantics that live in `approve_comment/2` and `hide_comment/2`: it
      # logged `comment_updated` instead of the moderation action, and bulk
      # Approve published deleted comments — the very thing the single-row
      # menu refuses to offer, and the same swap this sweep fixed one screen
      # over.
      #
      # All three return `{ok_count, error_count}`, which every branch used
      # to throw away and flash success unconditionally — so a bulk action
      # where every row failed still reported "Comments approved".
      #
      # The failures are counted from what was ASKED, not from the error
      # count: the bulk functions drop a uuid they cannot load (missing, or
      # outside the rule) instead of counting it, so a selection of rows
      # deleted in another tab flashed "0 comments approved" as a success.
      # `requested - ok` answers the same for a missing row and an
      # out-of-scope one, so it tells nobody which is which.
      {ok_count, _err_count} =
        case action do
          "approve" -> PhoenixKitComments.bulk_approve(uuids, opts)
          "hide" -> PhoenixKitComments.bulk_hide(uuids, opts)
          "delete" -> bulk_delete(uuids, opts)
        end

      err_count = max(length(uuids) - ok_count, 0)
      socket = refresh(socket, rule)

      {:noreply,
       put_flash(socket, bulk_flash_kind(err_count), bulk_message(action, ok_count, err_count))}
    end
  end

  # Delete already routed through `delete_comment/2` inside
  # `bulk_update_status/3`; kept on that path so its soft-delete bookkeeping
  # stays in one place.
  defp bulk_delete(uuids, opts) do
    PhoenixKitComments.bulk_update_status(uuids, "deleted", opts)
  end

  ## --- Private ---

  # Every single-row moderation action goes through here, for the reason the
  # bulk path was given the same treatment one screen over: each of these
  # four handlers threw the context's return value away and flashed success
  # unconditionally. A refused or failed moderation therefore told the admin
  # it had worked, and — `Activity.log_comment/3` only logs the `{:ok, _}`
  # clause — left nothing behind to contradict it. Now the result decides the
  # flash, and a failure is logged.
  #
  # The row is read through the viewer's moderation rule, computed fresh: a
  # uuid outside it is "Comment not found", the same answer as a uuid that
  # does not exist.
  defp moderate(socket, uuid, fun, messages) do
    rule = moderation_rule(socket)

    with :ok <- check_authorization(socket),
         %Comment{} = comment <- PhoenixKitComments.get_comment_for_moderation(uuid, rule),
         {:ok, _updated} <- fun.(comment, Actor.opts(socket)) do
      {:noreply,
       socket
       |> refresh(rule)
       |> put_flash(:info, Keyword.fetch!(messages, :ok))}
    else
      {:error, :unauthorized} ->
        {:noreply, put_flash(socket, :error, gettext("Not authorized"))}

      nil ->
        {:noreply, put_flash(socket, :error, gettext("Comment not found"))}

      {:error, reason} ->
        Logger.warning("Comment moderation failed for #{uuid}: #{failure_reason(reason)}")

        {:noreply,
         socket
         |> refresh(rule)
         |> put_flash(:error, Keyword.fetch!(messages, :error))}
    end
  end

  defp reload_viewing_comment(socket, uuid, rule) do
    case socket.assigns[:viewing_comment] do
      %{uuid: ^uuid} ->
        case PhoenixKitComments.get_comment_for_moderation(uuid, rule,
               preload: [:user, media: :file]
             ) do
          nil ->
            assign(socket, :viewing_comment, nil)

          fresh ->
            # refresh/2 rebuilt :resource_context from the list alone; the
            # modal's own record is merged back so its chip still resolves.
            socket
            |> assign(:viewing_comment, fresh)
            |> assign(:resource_context, modal_context(socket.assigns.resource_context, fresh))
        end

      _ ->
        socket
    end
  end

  # The changeset itself carries the comment body; `errors` carries the
  # field, the message and the validation options and nothing else. Same
  # reason the settings-save path logs a struct name rather than
  # `Exception.message/1`.
  defp failure_reason(%Ecto.Changeset{errors: errors}), do: inspect(errors)
  defp failure_reason(reason), do: inspect(reason)

  defp assign_filter_defaults(socket) do
    socket
    |> assign(:page, 1)
    |> assign(:per_page, 20)
    |> assign(:search, "")
    |> assign(:filter_resource_type, nil)
    |> assign(:filter_status, nil)
  end

  # URL params are whatever the address bar says, and a link can be sent to
  # a moderator: `?search[x]=1`, `?page[]=1`, `?status[]=x` each crashed the
  # page (String.trim on a map, no `parse_int` clause, an Ecto cast). Only
  # strings are taken, and a status outside the four there are is ignored.
  defp apply_params(socket, params) do
    socket
    |> assign(:page, parse_int(params["page"], 1))
    |> assign(:search, string_param(params["search"]) || "")
    |> assign(:filter_resource_type, blank_to_nil(string_param(params["resource_type"])))
    |> assign(:filter_status, status_param(params["status"]))
  end

  @statuses ~w(published pending hidden deleted)

  defp status_param(status) when status in @statuses, do: status
  defp status_param(_status), do: nil

  defp string_param(value) when is_binary(value), do: value
  defp string_param(_value), do: nil

  defp search_query(%{"query" => query}) when is_binary(query), do: String.trim(query)
  defp search_query(_search), do: nil

  defp string_params(params, keys) when is_map(params) do
    params
    |> Map.take(keys)
    |> Map.filter(fn {_key, value} -> is_binary(value) end)
  end

  defp string_params(_params, _keys), do: %{}

  # The modal's comment may not be on the current page (a deep link, a
  # search since cleared), so resolve its resource too. It passed the rule
  # to be loaded at all, so its record may be named.
  defp modal_context(context, nil), do: context

  defp modal_context(context, comment) do
    if Map.has_key?(context, {comment.resource_type, comment.resource_uuid}),
      do: context,
      else: Map.merge(context, PhoenixKitComments.resolve_resource_context([comment]))
  end

  defp moderation_rule(socket) do
    PhoenixKitComments.moderation_scope(socket.assigns[:phoenix_kit_current_scope])
  end

  # Everything the page shows that depends on who is looking, from ONE rule:
  # the list and its count, the stat tiles, the type filter, whether emails
  # and the settings shortcut show. `close_modal: false` keeps the open
  # full-comment modal for the attachment removal, which reloads it itself.
  defp refresh(socket, rule, opts \\ []) do
    scope = socket.assigns[:phoenix_kit_current_scope]

    socket
    |> assign(:scoped, rule != :all)
    |> assign(:show_emails, show_emails?(scope))
    |> assign(:can_change_settings, PhoenixKitComments.can_change_settings?(scope))
    |> assign(:page_subtitle, subtitle(rule))
    |> assign(:stats, PhoenixKitComments.comment_stats(rule))
    |> assign(:resource_types, PhoenixKitComments.list_resource_types(rule))
    |> load_comments(rule, Keyword.get(opts, :close_modal, true))
  end

  defp subtitle(:all), do: gettext("Moderate comments across all content")
  defp subtitle(_rule), do: gettext("Moderate comments on records you manage")

  defp load_comments(socket, rule, close_modal?) do
    result = list_page(socket, rule, socket.assigns.page)

    # A page past the end is clamped to the last one. Approving the only row
    # of the last page under a status filter left "No comments found" — and
    # no pagination to get back with — while the earlier pages still held
    # rows; a hand-edited `?page=9` of 2 also drew its links backwards.
    last_page = max(result.total_pages, 1)

    {socket, result} =
      if socket.assigns.page > last_page,
        do: {assign(socket, :page, last_page), list_page(socket, rule, last_page)},
        else: {socket, result}

    # Every listed comment passed the rule, so its record may be named. Its
    # parent need not have: a reply's parent may sit on another resource.
    comments = Enum.map(result.comments, &drop_unmoderatable_parent(&1, rule))
    resource_context = PhoenixKitComments.resolve_resource_context(comments)

    socket
    |> assign(:comments, comments)
    |> assign(:total, result.total)
    |> assign(:total_pages, result.total_pages)
    |> assign(:resource_context, resource_context)
    # Reloading the list (an action, filter, or navigation) closes the open
    # full-comment modal so it never shows stale content — except when the
    # caller reloads the modal itself (`close_modal: false`).
    |> then(fn socket ->
      if close_modal?, do: assign(socket, :viewing_comment, nil), else: socket
    end)
  end

  defp list_page(socket, rule, page) do
    PhoenixKitComments.list_all_comments(
      page: page,
      per_page: socket.assigns.per_page,
      search: socket.assigns.search,
      resource_type: socket.assigns.filter_resource_type,
      status: socket.assigns.filter_status,
      moderation: rule
    )
  end

  defp drop_unmoderatable_parent(%Comment{parent: %Comment{} = parent} = comment, rule) do
    if PhoenixKitComments.moderation_allows?(rule, parent.resource_type, parent.resource_uuid),
      do: comment,
      else: %{comment | parent: nil}
  end

  defp drop_unmoderatable_parent(comment, _rule), do: comment

  # The stats, the type filter and the list load in `handle_params/3`, from
  # the viewer's moderation rule.
  defp maybe_load_dashboard_data(socket) do
    if connected?(socket),
      do: assign(socket, :project_title, Settings.get_project_title()),
      else: socket
  end

  defp empty_stats,
    do: %{total: 0, published: 0, pending: 0, hidden: 0, deleted: 0}

  defp build_url_params(assigns, overrides) do
    params =
      %{}
      |> maybe_put("page", Map.get(overrides, "page", to_string(assigns.page)))
      |> maybe_put("search", Map.get(overrides, "search", assigns.search))
      |> maybe_put(
        "resource_type",
        Map.get(overrides, "resource_type", assigns.filter_resource_type)
      )
      |> maybe_put("status", Map.get(overrides, "status", assigns.filter_status))

    URI.encode_query(params)
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, _key, ""), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  # Capped: `?page=99999999999999999999` overflowed the query's OFFSET
  # (`DBConnection.EncodeError`). Anything not a string is the default.
  @max_page 1_000_000

  defp parse_int(str, default) when is_binary(str) do
    case Integer.parse(str) do
      {n, _} -> n |> max(1) |> min(@max_page)
      :error -> default
    end
  end

  defp parse_int(_value, default), do: default

  defp blank_to_nil(nil), do: nil
  defp blank_to_nil(""), do: nil
  defp blank_to_nil(val), do: val

  defp bulk_flash_kind(0), do: :info
  defp bulk_flash_kind(_), do: :error

  # One whole sentence per action and outcome. These were one sentence with
  # the action spliced in ("%{count} comments %{action}"), which a locale
  # cannot agree with its count and subject (Russian "одобрен"/"одобрены"/
  # "одобрено"), and whose failure form the translators rendered as the
  # success one.
  defp bulk_message("approve", ok, 0),
    do: ngettext("%{count} comment approved", "%{count} comments approved", ok, count: ok)

  defp bulk_message("approve", 0, failed),
    do:
      ngettext(
        "%{count} comment could not be approved",
        "%{count} comments could not be approved",
        failed,
        count: failed
      )

  defp bulk_message("approve", ok, failed),
    do: gettext("%{ok} approved, %{failed} failed", ok: ok, failed: failed)

  defp bulk_message("hide", ok, 0),
    do: ngettext("%{count} comment hidden", "%{count} comments hidden", ok, count: ok)

  defp bulk_message("hide", 0, failed),
    do:
      ngettext(
        "%{count} comment could not be hidden",
        "%{count} comments could not be hidden",
        failed,
        count: failed
      )

  defp bulk_message("hide", ok, failed),
    do: gettext("%{ok} hidden, %{failed} failed", ok: ok, failed: failed)

  defp bulk_message("delete", ok, 0),
    do: ngettext("%{count} comment deleted", "%{count} comments deleted", ok, count: ok)

  defp bulk_message("delete", 0, failed),
    do:
      ngettext(
        "%{count} comment could not be deleted",
        "%{count} comments could not be deleted",
        failed,
        count: failed
      )

  defp bulk_message("delete", ok, failed),
    do: gettext("%{ok} deleted, %{failed} failed", ok: ok, failed: failed)

  # The date in the site's (or the viewer's country's) date format and time
  # zone. `Calendar.strftime(…, "%b %d, %Y")` wrote English month names on
  # every locale. The two settings are read once at mount, not per row.
  defp date_settings do
    Settings.get_settings_cached(["date_format", "time_zone"], %{
      "date_format" => "Y-m-d",
      "time_zone" => "0"
    })
  end

  defp format_date(datetime, settings),
    do: PhoenixKit.Utils.Date.format_datetime_with_cached_settings(datetime, settings)

  defp check_authorization(socket) do
    if PhoenixKitComments.can_moderate?(socket.assigns[:phoenix_kit_current_scope]),
      do: :ok,
      else: {:error, :unauthorized}
  end

  defp authorized(socket, fun) do
    case check_authorization(socket) do
      :ok -> fun.()
      {:error, :unauthorized} -> {:noreply, put_flash(socket, :error, gettext("Not authorized"))}
    end
  end

  # Whether the page may print authors' emails, assigned by `refresh/2`.
  # Core swaps `:phoenix_kit_current_scope` in place when a role's grants
  # change (a halting handle_info hook, no handle_params), so a MOUNT-time
  # flag kept showing emails — in the modal opened afterwards too — to a
  # moderator whose `comments.moderate_all` had just been revoked. That hook
  # calls `phoenix_kit_scope_changed/1` before halting, which runs
  # `refresh/2`, so the assign follows the live scope. It used to be asked
  # per row and per card field on every render instead: two `Scope.can?`
  # checks each, each rebuilding the module registry's feature checks.
  defp show_emails?(scope),
    do: PhoenixKitComments.can_moderate?(scope) and PhoenixKitComments.can_moderate_all?(scope)

  # Who wrote it. The email only for a `comments.moderate_all` holder:
  # seeing a comment on a record you manage is not a licence to its author's
  # address. Everyone else sees the name the public thread shows.
  # The address goes through `User.delivery_email/1`: an organization's
  # `email` is an internal `.invalid` placeholder never shown to anyone, and
  # its contact address may be missing, when the name stands in.
  defp author_label(%{user: nil}, _show_emails), do: nil

  defp author_label(%{user: user} = comment, true),
    do: User.delivery_email(user) || CommentsComponent.author_name(comment)

  defp author_label(comment, false), do: CommentsComponent.author_name(comment)

  # The author as the page prints it, with the person who wrote for an
  # organization's account behind it ("Company · via Anna"). A moderator
  # sees the person whatever the thread shows its readers, and on a comment
  # posted as a project too: this page is where "who wrote this" is answered.
  # The person's name is the one frozen on the comment; no email.
  defp author_line(comment, show_emails) do
    author =
      if comment.user,
        do: author_label(comment, show_emails),
        else: gettext("Deleted user")

    case Comment.acting_person_name(comment) do
      nil -> author
      person -> CommentsComponent.author_via_person(author, person)
    end
  end

  defp resource_info(resource_context, comment) do
    Map.get(resource_context, {comment.resource_type, comment.resource_uuid})
  end

  # Final navigable URL for a resolved resource: core's own rule for prefixing
  # phoenix_kit paths (`ResourceLinks.url/1`), plus the annotation deep-link
  # param for file comments.
  defp resource_url(comment, info),
    do: info |> PhoenixKit.ResourceLinks.url() |> CommentsComponent.with_annotation(comment)

  # The resource shown as a compact clickable chip — a thumbnail for image
  # files (else the type badge) + the truncated title. Shared by the desktop
  # table cell and the mobile card view.
  attr(:comment, :map, required: true)
  attr(:resource_context, :map, required: true)
  attr(:class, :string, default: "")

  defp resource_chip(assigns) do
    assigns = assign(assigns, :info, resource_info(assigns.resource_context, assigns.comment))

    ~H"""
    <%= if @info do %>
      <%!-- Prefixed paths are phoenix_kit LiveView routes, so SPA-navigate.
           Non-prefixed paths come from host-configured templates and may point
           at a plain controller page or an external URL — use a real href there,
           since live navigation only works between LiveViews in the session. --%>
      <.link
        :if={@info[:prefixed]}
        navigate={resource_url(@comment, @info)}
        class={[chip_class(), @class]}
        title={@info[:full_title] || @info.title}
      >
        <.resource_chip_body comment={@comment} info={@info} />
      </.link>
      <.link
        :if={!@info[:prefixed]}
        href={resource_url(@comment, @info)}
        class={[chip_class(), @class]}
        title={@info[:full_title] || @info.title}
      >
        <.resource_chip_body comment={@comment} info={@info} />
      </.link>
    <% else %>
      <%!-- No handler and no path template for this resource_type — render a
           neutral, intentional-looking chip (humanized type + short uuid)
           rather than a bare uuid. Hosts can make it clickable without code by
           adding a path template in Settings → Comments → Resource Paths. --%>
      <div
        class={[
          "inline-flex items-center gap-1.5 max-w-[200px] py-0.5 px-2.5 rounded-full bg-base-200 align-middle",
          @class
        ]}
        title={"#{humanize_resource_type(@comment.resource_type)}: #{@comment.resource_uuid}"}
      >
        <.icon name="hero-tag" class="w-3.5 h-3.5 text-base-content/40 shrink-0" />
        <span class="truncate text-xs text-base-content/70 min-w-0">
          {humanize_resource_type(@comment.resource_type)}
        </span>
        <span class="text-xs font-mono text-base-content/40 shrink-0">
          {String.slice(to_string(@comment.resource_uuid), 0..5)}
        </span>
      </div>
    <% end %>
    """
  end

  defp chip_class do
    "inline-flex items-center gap-1.5 max-w-[240px] py-0.5 pl-1 pr-2.5 rounded-full bg-base-200 hover:bg-base-300 transition-colors no-underline align-middle"
  end

  # The chip's inner content. An uncropped thumbnail is a CSS background,
  # which needs no handler: a picture that fails simply leaves the
  # placeholder colour (an `<img onerror=…>` is blocked by a strict
  # `script-src` CSP). A cropped one (`:thumb_style`, a person's avatar crop;
  # Max, 2026-11-26) is an `<img>` placed in a round frame, since no
  # background can follow the crop's geometry; a broken one is removed by
  # this module's own `data-pkc-img-error` listener in the bundle, leaving
  # the frame's placeholder colour.
  attr(:comment, :map, required: true)
  attr(:info, :map, required: true)

  defp resource_chip_body(assigns) do
    ~H"""
    <span
      :if={@info[:thumb_url] && @info[:thumb_style]}
      class="relative w-5 h-5 overflow-hidden rounded-full bg-base-300 shrink-0"
    ><img src={@info.thumb_url} alt="" style={@info.thumb_style} data-pkc-img-error="remove" /></span>
    <span
      :if={@info[:thumb_url] && !@info[:thumb_style]}
      class="w-5 h-5 rounded-full bg-base-300 bg-cover bg-center shrink-0"
      style={"background-image: url('#{@info.thumb_url}')"}
    />
    <span :if={!@info[:thumb_url]} class="badge badge-ghost badge-xs shrink-0">
      {humanize_resource_type(@comment.resource_type)}
    </span>
    <span class="truncate text-sm min-w-0">{@info.title}</span>
    """
  end

  # Enough source for one clamped line of preview. A plain character cut: it
  # can slice a markdown token in two, which only costs that token its
  # formatting in a one-line preview (the modal renders the whole body).
  @preview_chars 200

  defp preview_source(content) when is_binary(content) do
    if String.length(content) > @preview_chars do
      String.slice(content, 0, @preview_chars) <> "…"
    else
      content
    end
  end

  defp preview_source(content), do: content

  # "test_page" -> "Test Page". Used for the no-handler fallback chip so an
  # unconfigured resource type reads as a label, not a raw key.
  defp humanize_resource_type(type) when is_binary(type) and type != "" do
    # Per WORD. `String.capitalize/1` lowercases the whole string, so
    # "api_key" became "Api key" and "GitHubRepo" became "Githubrepo".
    type
    |> String.replace(["_", "-"], " ")
    |> String.split(" ", trim: true)
    |> Enum.map_join(" ", &String.capitalize/1)
  end

  defp humanize_resource_type(_), do: gettext("Resource")

  # Reply indicator with a clickable parent preview. Clicking filters the list
  # to the parent by searching its uuid — so the original comment shows on its
  # own (full content + its resource chip / shape deep-link).
  attr(:comment, :map, required: true)

  defp reply_indicator(assigns) do
    ~H"""
    <div
      :if={@comment.depth > 0}
      class="flex items-center gap-1 text-base-content/50 text-xs mb-0.5"
    >
      <.icon name="hero-arrow-uturn-right-mini" class="size-3 shrink-0" />
      <span class="shrink-0">{gettext("Reply")}</span>
      <.link
        :if={@comment.parent}
        patch={
          Routes.path("/admin/comments?#{URI.encode_query(%{"search" => @comment.parent.uuid})}")
        }
        class="truncate max-w-[240px] text-left hover:text-base-content hover:underline"
        title={gettext("Show the original comment")}
      >
        {gettext("— Re: %{snippet}", snippet: parent_snippet(@comment.parent))}
      </.link>
    </div>
    """
  end

  # A short preview of the parent comment for the "— Re: …" reply label.
  # Parents can be GIF/attachment-only, so `content` may be nil/blank — fall
  # back to a placeholder instead of crashing on `String.slice(nil, _)`.
  defp parent_snippet(%{content: content}) when is_binary(content) and content != "",
    do: String.slice(content, 0..39)

  defp parent_snippet(_parent), do: gettext("[no text]")

  # One-line clickable comment preview. When the comment is longer than the line
  # (multi-line or long), a "Read more" cue makes it obvious it's truncated;
  # clicking anywhere opens the full-comment modal. Shared by table + card.
  attr(:comment, :map, required: true)

  defp comment_content_preview(assigns) do
    ~H"""
    <div
      class="group flex items-center gap-2 cursor-pointer"
      role="button"
      tabindex="0"
      phx-click="view_comment"
      phx-keydown="view_comment"
      phx-key="Enter"
      phx-value-uuid={@comment.uuid}
      title={gettext("Click to read the full comment")}
    >
      <div class="min-w-0 flex-1">
        <%!-- Media-only comments (GIF / attachment, no text) would render an
             empty preview; show a placeholder so the row isn't invisible. --%>
        <span
          :if={blank_content?(@comment.content)}
          class="inline-flex items-center gap-1 text-sm italic text-base-content/50"
        >
          <.icon name={media_icon(@comment)} class="w-4 h-4 shrink-0" />
          {media_placeholder(@comment)}
        </span>
        <%!-- Truncated at the SOURCE. This parsed and sanitised every
             comment body in full, per row, only to clamp the result to one
             line with CSS — the whole render cost for a single line of
             output. --%>
        <.comment_markdown
          :if={not blank_content?(@comment.content)}
          content={preview_source(@comment.content)}
          compact
          class="text-sm line-clamp-1"
        />
      </div>
      <span
        :if={preview_truncated?(@comment.content)}
        class="shrink-0 inline-flex items-center gap-0.5 text-xs font-medium text-primary group-hover:underline"
      >
        {gettext("Read more")} <.icon name="hero-chevron-right-mini" class="w-3.5 h-3.5" />
      </span>
    </div>
    """
  end

  # Heuristic for "the one-line preview is truncated": multi-line content, or a
  # single line long enough to overflow the narrow content column.
  defp preview_truncated?(content) when is_binary(content) do
    trimmed = String.trim(content)
    String.contains?(trimmed, "\n") or String.length(trimmed) > 50
  end

  defp preview_truncated?(_content), do: false

  # Comments may carry only a GIF or attachment, leaving `content` blank (see
  # `Comment.do_validate_content_or_media/2`). These helpers let the preview and
  # modal surface the media instead of an empty body.
  defp blank_content?(content), do: String.trim(to_string(content)) == ""

  # Only a GIF that Giphy serves, as in the thread: a moderator's browser
  # fetches what is printed here.
  defp comment_gif_url(%{metadata: %{"giphy" => %{"url" => url}}}) when is_binary(url) do
    if PhoenixKitComments.giphy_url?(url), do: url
  end

  defp comment_gif_url(_comment), do: nil

  # `media` is only preloaded for the modal's single comment; list rows leave it
  # unloaded (an `Ecto.Association.NotLoaded`), which falls through to 0.
  defp attachment_count(%{media: media}) when is_list(media), do: length(media)
  defp attachment_count(_comment), do: 0

  # The modal's attachments, in order, each with its file (a row whose file
  # is gone has nothing to show).
  defp modal_attachments(%{media: media}) when is_list(media),
    do: media |> Enum.filter(&match?(%{file: %{}}, &1)) |> Enum.sort_by(& &1.position)

  defp modal_attachments(_comment), do: []

  # Whether removing an attachment from the modal's comment would leave it
  # showing nothing (`PhoenixKitComments.detach_comment_media/3` refuses that
  # while the comment is not deleted): then the modal offers "Delete comment
  # and remove attachment" in one step instead.
  defp attachment_is_all_content?(%{status: "deleted"}), do: false

  defp attachment_is_all_content?(comment) do
    attachment_count(comment) == 1 and blank_content?(comment.content) and
      is_nil(comment_gif_url(comment))
  end

  defp delete_unless_deleted(%Comment{status: "deleted"}, _opts), do: :ok

  defp delete_unless_deleted(%Comment{} = comment, opts) do
    case PhoenixKitComments.delete_comment(comment, opts) do
      {:ok, _deleted} -> :ok
      {:error, :already_deleted} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp media_placeholder(comment) do
    if comment_gif_url(comment), do: gettext("GIF"), else: gettext("Attachment")
  end

  defp media_icon(comment) do
    if comment_gif_url(comment), do: "hero-photo", else: "hero-paper-clip"
  end

  # Status-aware row-action menu. The offered actions depend on the comment's
  # status: a deleted comment can only be Restored (not approved/hidden/deleted
  # again); otherwise Approve (unless already published), Hide (unless already
  # hidden), and Delete. Shared by the table and card views (distinct ids).
  attr(:comment, :map, required: true)
  attr(:id, :string, required: true)

  defp comment_actions_menu(assigns) do
    ~H"""
    <.table_row_menu id={@id} label={gettext("Comment actions")}>
      <.table_row_menu_button
        :if={@comment.status not in ["published", "deleted"]}
        phx-click="approve"
        phx-disable-with={gettext("Approving…")}
        phx-value-uuid={@comment.uuid}
        icon="hero-check"
        label={gettext("Approve")}
        variant="success"
      />
      <.table_row_menu_button
        :if={@comment.status not in ["hidden", "deleted"]}
        phx-click="hide"
        phx-disable-with={gettext("Hiding…")}
        phx-value-uuid={@comment.uuid}
        data-confirm={
          gettext(
            "Hide this comment? The people it mentions keep their notification and its link, but the comment's words are removed from it for good. Approving it later will not bring them back or notify them again."
          )
        }
        icon="hero-eye-slash"
        label={gettext("Hide")}
        variant="warning"
      />
      <.table_row_menu_button
        :if={@comment.status == "deleted"}
        phx-click="restore"
        phx-disable-with={gettext("Restoring…")}
        phx-value-uuid={@comment.uuid}
        icon="hero-arrow-uturn-left"
        label={gettext("Restore")}
        variant="success"
      />
      <.table_row_menu_divider :if={@comment.status != "deleted"} />
      <.table_row_menu_button
        :if={@comment.status != "deleted"}
        phx-click="delete"
        phx-value-uuid={@comment.uuid}
        phx-disable-with={gettext("Deleting…")}
        data-confirm={gettext("Delete this comment?")}
        icon="hero-trash"
        label={gettext("Delete")}
        variant="error"
      />
    </.table_row_menu>
    """
  end

  defp status_badge_class("published"), do: "badge badge-success badge-sm"
  defp status_badge_class("pending"), do: "badge badge-warning badge-sm"
  defp status_badge_class("hidden"), do: "badge badge-info badge-sm"
  defp status_badge_class("deleted"), do: "badge badge-error badge-sm"
  defp status_badge_class(_), do: "badge badge-ghost badge-sm"

  # Literal `gettext/1` per clause, because the extractor only sees literals —
  # the msgids already exist and are already translated, since the stat tiles
  # and the filter dropdown on this very page use them. The badge printed the
  # raw DB enum instead, so a Russian admin saw the filter say
  # "Опубликовано" and the badge next to it say "published".
  defp status_label("published"), do: gettext("Published")
  defp status_label("pending"), do: gettext("Pending")
  defp status_label("hidden"), do: gettext("Hidden")
  defp status_label("deleted"), do: gettext("Deleted")
  defp status_label(other), do: other

  # The core card renders a `card_fields` entry's `value` as safe HTML, so the
  # grid view can show the same status badge as the table column instead of a
  # bare string. `status` is a fixed enum, but escape the label defensively.
  defp status_badge_value(status) do
    status = to_string(status)

    text =
      status |> status_label() |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

    Phoenix.HTML.raw(~s(<span class="#{status_badge_class(status)}">#{text}</span>))
  end
end
