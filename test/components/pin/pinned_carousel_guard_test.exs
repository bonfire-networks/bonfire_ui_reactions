defmodule Bonfire.UI.Reactions.PinnedCarouselGuardTest do
  # widgets render inside the page's process, so a load that failed (eg. a query that timed out) shows as an empty widget, not a crash. For the spotlight the cache keeps the failure for a few minutes (see `Bonfire.Common.CacheTest`, "with guard: true"); a group's or topic's pins are not cached, so a raise is reported and they show as none
  use Bonfire.UI.Reactions.ConnCase, async: false
  use Surface.LiveViewTest

  alias Bonfire.Common.Cache
  alias Bonfire.UI.Reactions.PinnedCarouselLive

  defp carousel(assigns) do
    render_surface do
      ~F"""
      <PinnedCarouselLive
        id="pins"
        scope={@scope}
        scope_object={@scope_object}
        hide_empty={false}
        __context__={@__context__}
      />
      """
    end
  end

  test "while a failed load is kept in the cache, the spotlight shows as empty" do
    viewer = fake_user!(fake_account!())

    # the entry of whichever circle the component loads as, since its signed-in context doesn't always reach it when rendered alone
    for circle <- ["guest", "local"] do
      key = "instance_pins_activities:#{circle}:#{Bonfire.Social.Feeds.widget_origin_key()}"
      on_exit(fn -> Cache.remove(key) end)
      Cache.put(key, {:error, %RuntimeError{message: "the query timed out"}}, async: false)
    end

    html = carousel(%{scope: :instance, scope_object: nil, __context__: %{current_user: viewer}})

    assert html =~ "Nothing in the spotlight yet"
  end

  test "a group's pins that fail to load show as empty" do
    viewer = fake_user!(fake_account!())

    Repatch.patch(Bonfire.Social.Pins, :list_pinned_activities, fn _scope, _opts ->
      raise "the query timed out"
    end)

    html =
      carousel(%{scope: :group, scope_object: viewer, __context__: %{current_user: viewer}})

    assert html =~ "Nothing in the spotlight yet"
  end
end
