defmodule Bonfire.Social.Boosts.LiveHandler do
  use Bonfire.UI.Common.Web, :live_handler

  # a guest is sent to the remote interaction flow by the handler itself
  @guest_allowed_events ~w(boost)
  import Untangle

  # The URL is appended to the body server-side (via `prepare_post_attrs`'s
  # `:append_url` option) so the existing AP-quote pipeline still detects it.
  def handle_event("quote", %{"id" => object_id}, socket) do
    case Bonfire.UI.Common.SmartInput.LiveHandler.open_quoting(object_id, socket) do
      {:ok, _} -> {:noreply, socket}
      _ -> {:noreply, socket |> assign_error(l("Could not quote this post"))}
    end
  end

  # boost in LV stateful component (a nil object, from a component given only `object_id`, falls through to the id below)
  def handle_event("boost", params, %{assigns: %{object: %{id: _} = object}} = socket) do
    do_boost(object, params, socket)
  end

  # boost in LV
  def handle_event("boost", %{"id" => id} = params, socket) do
    do_boost(id, params, socket)
  end

  # unboost in LV
  def handle_event("undo", %{"id" => id} = params, socket) do
    with {:ok, _unboost} <- Bonfire.Social.Boosts.unboost(current_user_required!(socket), id) do
      boost_action(id, false, params, socket)
    end
  end

  # boost in LV
  def do_boost(object, params, socket) do
    with {:ok, current_user} <- current_user_or_remote_interaction(socket, "boost", object),
         {:ok, _boost} <-
           Bonfire.Social.Boosts.boost(current_user, object,
             object_creator: e(socket, :assigns, :creator, nil)
           ) do
      boost_action(object, true, params, socket)
    else
      {:error, :already_boosted} ->
        {:noreply, assign_error(socket, l("You already boosted this."))}

      {:error, e} ->
        error(e)
        {:noreply, assign_error(socket, e)}

      msg when is_binary(msg) ->
        # logged-in but not permitted (boundary) — not an error, so show a calm notice
        {:noreply,
         assign_flash(socket, :warning, l("The author has limited who can boost this post."))}

      other ->
        # for remote interaction redirect
        other
    end
  end

  defp boost_action(object, boost?, params, socket) do
    # the count rendered on the button is the source of truth for the optimistic update — the
    # socket's assign can be nil/stale (e.g. before the async batch preload lands)
    current_count = booster_count(params) || e(socket, :assigns, :boost_count, 0) || 0
    new_count = max(0, current_count + if(boost?, do: 1, else: -1))

    ComponentID.send_updates(
      Bonfire.UI.Reactions.BoostActionLive,
      uid(object),
      my_boost: boost?,
      boost_count: new_count
    )

    # with `feed_live_update_many_preload_mode` `:async_actions` or `:inline`, an activity's own boost button is part of its actions component, not a component of its own
    if ComponentID.component_ids(Bonfire.UI.Social.Activity.ActionsLive, uid(object)) != [],
      do:
        ComponentID.send_updates(
          Bonfire.UI.Social.Activity.ActionsLive,
          uid(object),
          # marked as preloaded, so that it isn't loaded again
          my_boost: boost?,
          boost_count: new_count,
          preloaded_async_actions: true
        )

    {:noreply,
     socket
     |> assign(:my_boost, boost?)
     |> assign(:boost_count, new_count)}
  end

  defp booster_count(%{"current_count" => a}), do: Types.maybe_to_integer(a, nil)
  defp booster_count(_), do: nil

  def update_many(assigns_sockets, opts \\ []) do
    {first_assigns, _socket} = List.first(assigns_sockets)

    update_many_async(
      assigns_sockets,
      update_many_opts(
        opts ++
          [
            id:
              e(first_assigns, :feed_name, nil) || e(first_assigns, :feed_id, nil) ||
                e(first_assigns, :thread_id, nil) || id(first_assigns)
          ]
      )
    )
  end

  def update_many_opts(opts \\ []) do
    opts ++
      [
        assigns_to_params_fn: &assigns_to_params/1,
        preload_fn: &do_preload/3
      ]
  end

  defp assigns_to_params(assigns) do
    object = e(assigns, :object, nil)

    %{
      component_id: assigns.id,
      object: object || e(assigns, :object_id, nil),
      object_id: e(assigns, :object_id, nil) || uid(object),
      previous_my_boost: e(assigns, :my_boost, nil),
      previous_boost_count: e(assigns, :boost_count, nil)
      # previous_quote_permission: e(assigns, :quote_permission, nil)
    }
  end

  defp do_preload(list_of_components, list_of_ids, current_user) do
    my_states =
      if current_user,
        do:
          Bonfire.Social.Boosts.get!(current_user, list_of_ids,
            preload: false,
            skip_boundary_check: true
          )
          |> Map.new(fn l -> {e(l, :edge, :object_id, nil), true} end),
        else: %{}

    debug(my_states, "my_boosts")

    # # Batch load quote permissions
    # quote_permissions =
    #   if current_user do
    #     list_of_components
    #     |> Enum.map(& &1.object)
    #     |> filter_empty([])
    #     |> Bonfire.Social.Quotes.check_quote_permissions(current_user, ...)
    #   else
    #     %{}
    #   end

    show_counts? =
      !!Bonfire.Common.Settings.get([:ui, :show_activity_counts], nil, current_user: current_user)

    objects_counts =
      if show_counts? do
        list_of_components
        |> Enum.map(fn %{object: object} ->
          object
        end)
        |> filter_empty([])
        |> repo().maybe_preload(:boost_count, follow_pointers: false)
        |> Map.new(fn o -> {e(o, :id, nil), e(o, :boost_count, :object_count, nil)} end)
        |> debug("boost_counts")
      end

    list_of_components
    |> Map.new(fn component ->
      {component.component_id,
       %{
         my_boost:
           Map.get(my_states, component.object_id) || component.previous_my_boost || false,
         boost_count:
           e(objects_counts, component.object_id, nil) || component.previous_boost_count,
         # the setting resolved once for the whole batch, so badges skip the per-render lookup
         show_counts: show_counts?
         #  quote_permission:
         #    Map.get(quote_permissions, component.object_id) || component.previous_quote_permission
       }}
    end)
  end
end
