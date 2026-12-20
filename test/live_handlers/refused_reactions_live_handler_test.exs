defmodule Bonfire.UI.Reactions.RefusedReactionsLiveHandlerTest do
  @moduledoc """
  A like, boost or pin that the post's boundary refuses tells the user so in words, as a flash error.
  """
  use Bonfire.UI.Reactions.ConnCase, async: false
  @moduletag :ui

  setup do
    Process.put(:federating, false)

    %{author: fake_user!(fake_account!()), me: fake_user!(fake_account!())}
  end

  # a public post that the author took one role away from for `me`: they still see it, but the role refuses the reaction
  defp post_refusing!(author, me, role) do
    {:ok, post} =
      Bonfire.Posts.publish(
        current_user: author,
        post_attrs: %{post_content: %{html_body: "<p>refused</p>"}},
        boundary: "public",
        to_circles: %{me.id => role}
      )

    post
  end

  defp flash_error!(result) do
    case result do
      {:noreply, socket} -> socket.assigns.flash["error"] || flunk("no error flash")
      other -> flunk("expected {:noreply, socket}, got #{inspect(other)}")
    end
  end

  defp socket(user) do
    # on the struct because `assign/3` refuses the reserved `:flash`
    %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, flash: %{}}}
    |> Phoenix.Component.assign(:__context__, %{current_user: user})
  end

  test "a like that the boundaries refuse flashes why", %{author: author, me: me} do
    post = post_refusing!(author, me, "cannot_react_or_more")

    message =
      Bonfire.Social.Likes.LiveHandler.handle_event(
        "like",
        %{"direction" => "up", "id" => post.id},
        socket(me)
      )
      |> flash_error!()

    assert message =~ "permission"
    refute message =~ "Bonfire.Fail"
    refute Bonfire.Social.Likes.liked?(me, post)
  end

  test "a boost that the boundaries refuse flashes why", %{author: author, me: me} do
    post = post_refusing!(author, me, "cannot_share_or_more")

    message =
      Bonfire.Social.Boosts.LiveHandler.handle_event(
        "boost",
        %{"id" => post.id},
        socket(me)
      )
      |> flash_error!()

    assert message =~ "permission"
    refute message =~ "Bonfire.Fail"
    refute Bonfire.Social.Boosts.boosted?(me, post)
  end

  test "a pin that the boundaries refuse flashes why", %{author: author, me: me} do
    post = post_refusing!(author, me, "cannot_share_or_more")

    message =
      Bonfire.Social.Pins.LiveHandler.handle_event(
        "pin",
        %{"direction" => "up", "id" => post.id},
        socket(me)
      )
      |> flash_error!()

    assert message =~ "permission"
    refute message =~ "Bonfire.Fail"
    refute Bonfire.Social.Pins.pinned?(me, post)
  end
end
