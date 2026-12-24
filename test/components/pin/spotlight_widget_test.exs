defmodule Bonfire.UI.Reactions.SpotlightWidgetTest do
  @moduledoc "The Spotlight widget as guests get it, on the static render of its embed, which every flavour serves whatever its homepage is."
  use Bonfire.UI.Reactions.ConnCase, async: false

  alias Bonfire.Social.Pins

  setup do
    # the loader is cached for hours: start every test from the current DB state
    Pins.list_spotlight_activities(cache: :reset)
    # `:reset` takes no DB, so it still works once the test's sandbox is gone
    on_exit(fn -> Pins.list_spotlight_activities(cache: :reset) end)
    :ok
  end

  test "shows its pins one under the other when its layout is set so" do
    Process.put(
      [:bonfire_ui_reactions, Bonfire.UI.Reactions.PinnedCarouselLive, :layout],
      "stacked"
    )

    pin_to_spotlight!(["first stacked pin", "second stacked pin"])

    conn()
    |> get_conn_render("/embed/widget/instance_pinned?cache=skip")
    |> assert_has(
      "[data-widget-id=instance_pinned] [data-id=pinned_stacked] [data-role=pinned_card]",
      count: 2
    )
    |> refute_has("[data-widget-id=instance_pinned] [data-carousel-card]")
    |> refute_has("[data-widget-id=instance_pinned] [data-carousel-scroll]")
  end

  test "shows static-friendly previous/next controls with several pins" do
    pin_to_spotlight!(["first guest spotlight pin", "second guest spotlight pin"])

    conn()
    |> get_conn_render("/embed/widget/instance_pinned?cache=skip")
    |> assert_has(
      "[data-widget-id=instance_pinned] button[data-carousel-scroll=previous][aria-controls=instance_pinned_widget-track]"
    )
    |> assert_has(
      "[data-widget-id=instance_pinned] button[data-carousel-scroll=next][aria-controls=instance_pinned_widget-track]"
    )
    # no LiveView-only JS command, which would be mis-routed on the static guest page
    |> refute_has("[data-widget-id=instance_pinned] [data-carousel-scroll][phx-click]")
  end

  defp pin_to_spotlight!(bodies) do
    admin = fake_admin!(fake_account!())

    for body <- bodies do
      {:ok, post} =
        Bonfire.Posts.publish(
          current_user: admin,
          post_attrs: %{post_content: %{html_body: body}},
          boundary: "public"
        )

      Pins.pin(admin, post, :instance)
    end

    Pins.list_spotlight_activities(cache: :reset)
  end
end
