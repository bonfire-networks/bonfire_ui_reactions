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

  @doc "Shown beside the icon of the button that opens the menu, which is only an icon without it"
  prop trigger_text, :string, default: nil

  @doc "Replaces the classes of the button that opens the menu"
  prop trigger_class, :css_class, default: nil

  @doc "Whether the object can't be freely joined (a closed event), which the window with its QR code then says"
  prop closed, :boolean, default: false

  @doc "Whether the object is a reply, which has another icon in its QR code than a post"
  prop is_reply, :boolean, default: false

  @doc "The link to share when the object has none of its own"
  prop permalink, :string, default: nil

  @doc "The link that the menu copies and has the QR code of: the object's own, else the `permalink`."
  def share_url(object, permalink),
    do:
      (object && URIs.canonical_url(object)) ||
        (permalink && URIs.canonical_url(permalink))

  defp tooltip_opts(nil), do: ["data-tip": l("Share")]
  defp tooltip_opts(_trigger_text), do: []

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
