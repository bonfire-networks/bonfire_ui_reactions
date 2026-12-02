defmodule Bonfire.UI.Reactions.Feeds.EmojiReactionsTest do
  # Baseline for re-enabling emoji reactions (https://github.com/bonfire-networks/bonfire-app/issues/1280):
  # each test states what a person reacting, or reacted to, should see
  use Bonfire.UI.Reactions.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"

  # parked with emoji reactions disabled: none of these ran past a duplicate `unseen_count` badge id on every page (team-docs/plans/emoji-reactions.md)
  @moduletag :todo

  alias Bonfire.Common.Utils
  alias Bonfire.Social.Likes
  alias Bonfire.Posts
  import Bonfire.Files.Simulation
  import Phoenix.LiveViewTest, only: [element: 2, render_hook: 3]

  setup do
    Process.put([:bonfire, :feed_live_update_many_preload_mode], :inline)

    author_account = fake_account!()

    author =
      fake_user!(author_account)
      |> then(&Bonfire.Common.Settings.put([:ui, :show_activity_counts], true, current_user: &1))
      |> Utils.current_user()

    {:ok, post} =
      Posts.publish(
        current_user: author,
        post_attrs: %{post_content: %{html_body: "<p>a post to react to</p>"}},
        boundary: "public"
      )

    reactor_account = fake_account!()

    reactor =
      fake_user!(reactor_account)
      |> then(&Bonfire.Common.Settings.put([:ui, :show_activity_counts], true, current_user: &1))
      |> Utils.current_user()

    {:ok,
     post: post,
     author: author,
     author_account: author_account,
     reactor: reactor,
     reactor_account: reactor_account}
  end

  defp custom_emoji(user, shortcode \\ ":test:") do
    {:ok, context} =
      Bonfire.Files.EmojiUploader.add_emoji(user, icon_file(), "test custom emoji", shortcode)

    user = Utils.current_user(context)

    %{id: media_id} =
      Bonfire.Common.Settings.get([:custom_emoji, shortcode], nil, user) |> Map.new()

    {user, media_id}
  end

  defp like_button(post), do: "[data-id='like_action'][phx-value-id='#{post.id}']"

  # the picker pushes `add_reaction` to the like button's component (`pushEventTo(this.el, ...)`)
  defp push_reaction(session, post, params) do
    unwrap(session, fn view ->
      view
      |> element(like_button(post))
      |> render_hook("Bonfire.Social.Likes:add_reaction", Map.put(params, "id", post.id))
    end)
  end

  describe "the picker" do
    test "a signed-in user is offered the emoji picker on a post", %{
      post: post,
      reactor: reactor,
      reactor_account: reactor_account
    } do
      conn(user: reactor, account: reactor_account)
      |> visit("/post/#{post.id}")
      |> assert_has_or_open_browser("[aria-label='Add emoji reaction']")
    end
  end

  describe "my reaction on the post" do
    test "a unicode emoji I reacted with still shows on the post after a reload", %{
      post: post,
      reactor: reactor,
      reactor_account: reactor_account
    } do
      assert {:ok, _} = Likes.like(reactor, post, reaction_emoji: {"🎉", %{label: "tada"}})

      conn(user: reactor, account: reactor_account)
      |> visit("/post/#{post.id}")
      |> assert_has_or_open_browser("#{like_button(post)}[aria-pressed]", text: "🎉")
    end

    test "a unicode emoji I reacted with still shows in my feed after a reload", %{
      post: post,
      reactor: reactor,
      reactor_account: reactor_account
    } do
      assert {:ok, _} = Likes.like(reactor, post, reaction_emoji: {"🎉", %{label: "tada"}})

      conn(user: reactor, account: reactor_account)
      |> visit("/feed/explore")
      |> assert_has_or_open_browser("#{like_button(post)}[aria-pressed]", text: "🎉")
    end

    test "a custom emoji I reacted with shows as its image on the post", %{
      post: post,
      reactor: reactor,
      reactor_account: reactor_account
    } do
      {reactor, media_id} = custom_emoji(reactor)
      # the UI passes the custom emoji's id as `reaction_emoji`, not `reaction_media`
      assert {:ok, _} = Likes.like(reactor, post, reaction_emoji: media_id)

      conn(user: reactor, account: reactor_account)
      |> visit("/post/#{post.id}")
      |> assert_has_or_open_browser("#{like_button(post)}[aria-pressed] img")
    end

    test "picking a unicode emoji shows it on the button and counts it", %{
      post: post,
      reactor: reactor,
      reactor_account: reactor_account
    } do
      conn(user: reactor, account: reactor_account)
      |> visit("/post/#{post.id}")
      |> push_reaction(post, %{"emoji" => "🎉", "label" => "tada"})
      |> assert_has_or_open_browser("#{like_button(post)}[aria-pressed]", text: "🎉")
      |> assert_has("[data-role=like_count]", text: "1")

      assert Likes.liked?(reactor, post)
    end

    test "picking a custom emoji shows its image on the button and counts it", %{
      post: post,
      reactor: reactor,
      reactor_account: reactor_account
    } do
      {reactor, media_id} = custom_emoji(reactor)

      conn(user: reactor, account: reactor_account)
      |> visit("/post/#{post.id}")
      |> push_reaction(post, %{"emoji" => ":test:", "emoji_id" => media_id, "label" => "test"})
      |> assert_has_or_open_browser("#{like_button(post)}[aria-pressed] img")
      |> assert_has("[data-role=like_count]", text: "1")

      assert Likes.liked?(reactor, post)
    end

    test "picking a different emoji replaces my earlier reaction", %{
      post: post,
      reactor: reactor,
      reactor_account: reactor_account
    } do
      assert {:ok, _} = Likes.like(reactor, post, reaction_emoji: {"🔥", %{label: "fire"}})

      conn(user: reactor, account: reactor_account)
      |> visit("/post/#{post.id}")
      |> push_reaction(post, %{"emoji" => "🎉", "label" => "tada"})
      |> assert_has_or_open_browser("#{like_button(post)}[aria-pressed]", text: "🎉")
      |> refute_has(like_button(post), text: "🔥")
      |> assert_has("[data-role=like_count]", text: "1")
    end

    test "picking an emoji after a plain like turns the like into that reaction", %{
      post: post,
      reactor: reactor,
      reactor_account: reactor_account
    } do
      assert {:ok, _} = Likes.like(reactor, post)

      conn(user: reactor, account: reactor_account)
      |> visit("/post/#{post.id}")
      |> push_reaction(post, %{"emoji" => "🎉", "label" => "tada"})
      |> assert_has_or_open_browser("#{like_button(post)}[aria-pressed]", text: "🎉")
      |> assert_has("[data-role=like_count]", text: "1")
    end

    test "pressing my reaction takes it back", %{
      post: post,
      reactor: reactor,
      reactor_account: reactor_account
    } do
      assert {:ok, _} = Likes.like(reactor, post, reaction_emoji: {"🎉", %{label: "tada"}})

      conn(user: reactor, account: reactor_account)
      |> visit("/post/#{post.id}")
      |> click_button("#{like_button(post)}[aria-pressed]", "Like")
      |> refute_has("#{like_button(post)}[aria-pressed]")
      |> refute_has(like_button(post), text: "🎉")

      refute Likes.liked?(reactor, post)
    end
  end

  describe "the author" do
    test "sees the count of a reaction on their post", %{
      post: post,
      author: author,
      author_account: author_account,
      reactor: reactor
    } do
      assert {:ok, _} = Likes.like(reactor, post, reaction_emoji: {"🎉", %{label: "tada"}})

      conn(user: author, account: author_account)
      |> visit("/post/#{post.id}")
      |> assert_has_or_open_browser("[data-role=like_count]", text: "1")
    end

    test "sees the emoji in the notification after the reactor switched emoji", %{
      post: post,
      author: author,
      author_account: author_account,
      reactor: reactor
    } do
      assert {:ok, _} = Likes.like(reactor, post, reaction_emoji: {"🔥", %{label: "fire"}})
      assert {:ok, _} = Likes.like(reactor, post, reaction_emoji: {"🎉", %{label: "tada"}})

      conn(user: author, account: author_account)
      |> visit("/notifications")
      |> assert_has_or_open_browser("article [data-role='notification_subject']", text: "🎉")
      |> refute_has("article [data-role='notification_subject']", text: "🔥")
    end

    test "sees which emoji each person reacted with in the list of reactions", %{
      post: post,
      author: author,
      author_account: author_account,
      reactor: reactor
    } do
      other = fake_user!()
      assert {:ok, _} = Likes.like(reactor, post, reaction_emoji: {"🎉", %{label: "tada"}})
      assert {:ok, _} = Likes.like(other, post, reaction_emoji: {"👍", %{label: "thumbs up"}})

      conn(user: author, account: author_account)
      |> visit("/notifications")
      |> wait_async()
      |> click_button(
        "[data-id=feed] article [data-role='notification_subject'] button",
        "1 other"
      )
      |> assert_has_or_open_browser("[data-role='liker_list'] [data-role='liker']",
        text: reactor.profile.name
      )
      |> assert_has("[data-role='liker_list'] [data-role='liker']", text: "🎉")
      |> assert_has("[data-role='liker_list'] [data-role='liker']", text: "👍")
    end
  end
end
