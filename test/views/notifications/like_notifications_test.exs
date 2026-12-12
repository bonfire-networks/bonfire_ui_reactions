defmodule Bonfire.Social.Notifications.Likes.Test do
  use Bonfire.UI.Reactions.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  alias Bonfire.Common.Utils
  alias Bonfire.Social.Fake
  alias Bonfire.Social.Likes
  alias Bonfire.Posts
  import Bonfire.Files.Simulation

  describe "show" do
    # @tag Bonfire.Common.RuntimeConfig.skip_in_ci()
    test "likes on my posts (even from people I'm not following) in my notifications" do
      some_account = fake_account!()
      someone = fake_user!(some_account)

      attrs = %{post_content: %{html_body: "<p>here is an epic html post</p>"}}

      assert {:ok, post} =
               Posts.publish(current_user: someone, post_attrs: attrs, boundary: "public")

      liker = fake_user!()

      Likes.like(liker, post)

      conn = conn(user: someone, account: some_account)

      conn
      |> visit("/notifications")
      |> assert_has_or_open_browser("[data-id=feed] article", text: "epic html post")
      |> assert_has_or_open_browser("[data-id=feed] article", text: liker.profile.name)
      |> assert_has_or_open_browser("[data-id=feed] article", text: "liked")
    end

    test "emoji reactions on my posts from other users show in my notifications" do
      # Create the post author
      author_account = fake_account!()
      author = fake_user!(author_account)

      # Create a post
      attrs = %{post_content: %{html_body: "<p>here is a post to react to</p>"}}

      assert {:ok, post} =
               Posts.publish(current_user: author, post_attrs: attrs, boundary: "public")

      # Create another user who will react
      reactor = fake_user!()

      # Add an emoji reaction (using a standard emoji)
      emoji = "🎉"
      emoji_label = "celebrate"

      assert {:ok, reaction} =
               Likes.like(reactor, post, reaction_emoji: {emoji, %{label: emoji_label}})

      # Load the author's notifications page

      conn = conn(user: author, account: author_account)

      conn
      |> visit("/notifications")
      |> assert_has_or_open_browser("article", text: "post to react to")
      |> assert_has_or_open_browser("article", text: reactor.profile.name)
      |> assert_has_or_open_browser("article [data-role='notification_subject']", text: "🎉")
      |> assert_has_or_open_browser("article [data-role='notification_subject']",
        text: "reacted to your activity"
      )
    end

    test "custom emoji reactions on my posts from other users show in my notifications" do
      # Create the post author
      author_account = fake_account!()
      author = fake_user!(author_account)

      # Create a post
      attrs = %{post_content: %{html_body: "<p>here is a post to react to</p>"}}

      assert {:ok, post} =
               Posts.publish(current_user: author, post_attrs: attrs, boundary: "public")

      # Create another user who will react
      reactor = fake_user!()

      # Add an emoji reaction (using a standard emoji)
      label = "test custom emoji"
      shortcode = ":test:"

      {:ok, context} =
        Bonfire.Files.EmojiUploader.add_emoji(reactor, icon_file(), label, shortcode)

      reactor = Utils.current_user(context)

      setting = Bonfire.Common.Settings.get([:custom_emoji, shortcode], nil, reactor)
      assert media_id = setting[:id]

      assert {:ok, reaction} =
               Likes.like(reactor, post, reaction_media: media_id)

      # Load the author's notifications page

      conn = conn(user: author, account: author_account)

      conn
      |> visit("/notifications")
      |> assert_has_or_open_browser("article", text: "post to react to")
      |> assert_has("article", text: reactor.profile.name)
      |> assert_has_or_open_browser(
        "article [data-role='notification_subject'] img[alt*=':test:']"
      )
      # a custom emoji is not always square: it keeps its ratio in the square icon box
      |> assert_has(
        "article [data-role='notification_subject'] img.object-contain[alt*=':test:']"
      )
      |> assert_has_or_open_browser("article [data-role='notification_subject']",
        text: "reacted to your activity"
      )
    end

    test "multiple emoji reactions from different users show correctly in notifications" do
      # Create the post author
      author_account = fake_account!()
      author = fake_user!(author_account)

      # Create a post
      attrs = %{post_content: %{html_body: "<p>popular post</p>"}}

      assert {:ok, post} =
               Posts.publish(current_user: author, post_attrs: attrs, boundary: "public")

      # Create multiple users who will react
      reactor1 = fake_user!(author_account)
      reactor2 = fake_user!(author_account)

      label = "test custom emoji"
      shortcode = ":test:"

      {:ok, context} =
        Bonfire.Files.EmojiUploader.add_emoji(reactor2, icon_file(), label, shortcode)

      reactor2 = Utils.current_user(context)

      setting = Bonfire.Common.Settings.get([:custom_emoji, shortcode], nil, reactor2)
      assert media_id = setting[:id]

      # Add different emoji reactions
      assert {:ok, _} = Likes.like(reactor1, post, reaction_emoji: {"👍", %{label: "thumbs up"}})
      assert {:ok, _} = Likes.like(reactor2, post, reaction_media: media_id)

      # Load the author's notifications page
      conn = conn(user: author, account: author_account)

      # reactions to the same post are one card, naming one reactor and counting the rest
      conn
      |> visit("/notifications")
      |> wait_async()
      |> assert_has_or_open_browser("[data-id=feed] article", count: 1)
      |> assert_has_or_open_browser("[data-id=feed] article [data-role='notification_subject']",
        text: "and 1 other"
      )
      |> assert_has_or_open_browser("[data-id=feed] article [data-role='notification_subject']",
        text: "reacted to your activity"
      )
      # the card shows the emoji of one reaction, the most recent
      |> assert_has_or_open_browser(
        "[data-id=feed] article [data-role='notification_subject'] img[alt*=':test:']"
      )
      |> refute_has("[data-id=feed] article [data-role='notification_subject']", text: "👍")
      # the others are listed in a modal
      |> click_button(
        "[data-id=feed] article [data-role='notification_subject'] button",
        "1 other"
      )
      |> assert_has_or_open_browser("[data-role='liker_list'] [data-role='liker']",
        text: reactor1.profile.name
      )
      |> assert_has("[data-role='liker_list'] [data-role='liker']", text: reactor2.profile.name)
    end
  end
end
