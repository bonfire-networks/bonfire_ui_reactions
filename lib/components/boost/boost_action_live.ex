defmodule Bonfire.UI.Reactions.BoostActionLive do
  use Bonfire.UI.Common.Web, :stateful_component

  prop object_id, :any
  prop object, :any, default: nil
  prop creator, :any, default: nil
  prop object_type, :any
  prop object_boundary, :any, default: :skip_boundary_preload
  prop boost_count, :any
  prop showing_within, :atom

  # nil = look up the setting; a boolean skips the per-render settings lookup (see `show_activity_counts?/2`)
  prop show_counts, :any, default: nil
  prop my_boost, :any, default: nil
  prop parent_id, :any, default: nil
  # prop quote_permission, :any, default: nil

  @doc "The extra items other extensions add to this menu for an object type: the components configured under `config :bonfire, :ui, share_menu_items: [{ObjectType, Component}]` (a component, or a list of them, per type). Each is rendered in a menu entry with the `object`, `object_boundary` and `parent_id` assigns."
  def menu_items(object_type) when is_atom(object_type) and not is_nil(object_type),
    do: Config.get([:ui, :share_menu_items, object_type]) |> List.wrap()

  def menu_items(_), do: []

  def update_many(assigns_sockets),
    do: Bonfire.Social.Boosts.LiveHandler.update_many(assigns_sockets, caller_module: __MODULE__)

  # # Helper to use preloaded permission or fall back to checking
  # def quote_permission_or_check(nil, user, object),
  #   do: Bonfire.Social.Quotes.check_quote_permission(user, object)

  # def quote_permission_or_check(permission, _user, _object), do: permission
end
