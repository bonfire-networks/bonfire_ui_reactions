defmodule Bonfire.UI.Reactions.Boost.ShareMenuQRTest do
  @moduledoc "The \"Share QR code\" item in the Share (boost) menu of posts and comments, and the window it opens."
  use Bonfire.UI.Reactions.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  @moduletag :ui

  alias Bonfire.Common.URIs
  alias Bonfire.Posts

  @menu "[data-role=share_menu]"

  setup do
    Process.put([:bonfire, :feed_live_update_many_preload_mode], :inline)

    account = fake_account!()
    me = fake_user!(account)

    {:ok, conn: conn(user: me, account: account), me: me}
  end

  defp publish!(user, body, attrs \\ %{}) do
    {:ok, post} =
      Posts.publish(
        current_user: user,
        post_attrs: Map.merge(%{post_content: %{html_body: body}}, attrs),
        boundary: "public"
      )

    post
  end

  defp qr_image(link, icon),
    do: "[data-role=qr_code] img[src='#{Bonfire.UI.Common.QRCodeController.path(link, icon)}']"

  test "opens a window with the code and the link of a post", %{conn: conn, me: me} do
    post = publish!(me, "a post to show around")
    link = URIs.base_url() <> "/pub/objects/#{post.id}"

    conn
    |> visit("/feed/local")
    |> wait_async()
    |> assert_has("#{@menu} [data-role=boost_enabled]")
    |> refute_has("[data-role=qr_code]")
    |> click_button("#{@menu} [data-role=qr_link]", "Share QR code")
    |> assert_has(qr_image(link, "ph:note-pencil-fill"))
    |> assert_has("h3", text: "Scan to open this page")
    |> refute_has("[data-role=qr_closed_note]")
  end

  test "gives a remote post's address on the server it came from", %{conn: conn} do
    {post, _} = Bonfire.Social.Fake.create_test_content(:remote, nil, nil)
    link = URIs.canonical_url(post, preload_if_needed: true)
    assert link == "https://example.local/post/1"

    conn
    |> visit("/feed/remote")
    |> wait_async()
    |> click_button("#{@menu} [data-role=qr_link]", "Share QR code")
    |> assert_has(qr_image(link, "ph:note-pencil-fill"))
  end

  test "has Copy link, which the more menu then doesn't", %{conn: conn, me: me} do
    post = publish!(me, "a post to copy the link of")
    copy = "a[phx-hook=Copy][data-clipboard-text='#{URIs.base_url()}/pub/objects/#{post.id}']"

    conn
    |> visit("/feed/local")
    |> wait_async()
    |> assert_has("#{@menu} #{copy}", text: "Copy link")
    |> assert_has("[data-id=more_menu]")
    |> refute_has("[data-id=more_menu] #{copy}")
  end

  test "is there for a comment, with the comment's own link", %{conn: conn, me: me} do
    post = publish!(me, "the start of a thread")
    comment = publish!(me, "a comment to show around", %{reply_to_id: post.id})

    conn
    |> visit("/discussion/#{comment.id}")
    |> wait_async()
    |> assert_has("article", text: "a comment to show around")
    |> click_button("#{@menu} [data-id='qr_#{comment.id}'] [data-role=qr_link]", "Share QR code")
    # not the icon of a post
    |> assert_has(
      qr_image(URIs.base_url() <> "/pub/objects/#{comment.id}", "ph:chat-circle-fill")
    )
  end

  test "a visitor gets the window in the page, with the image left to load when it opens", %{
    me: me
  } do
    post = publish!(me, "a post for visitors")

    conn()
    |> get_conn_render("/post/#{post.id}")
    |> assert_has("#{@menu} [data-role=qr_link]", text: "Share QR code")
    |> assert_has("#{@menu} dialog [data-role=qr_code] img[loading=lazy]")
  end

  test "the menu is called Share, also in its button's tooltip", %{conn: conn, me: me} do
    publish!(me, "a post with a menu")

    conn
    |> visit("/feed/local")
    |> wait_async()
    |> assert_has("#{@menu} button[aria-label='Share'][data-tip='Share']")
  end

  test "the QR items and their links take no queries", %{me: me} do
    publish!(me, "the first post")
    publish!(me, "the second post")

    test_pid = self()

    # the modules that led to each query. A visitor's page is rendered in this process, so its queries are too
    :telemetry.attach(
      "share-menu-queries",
      Bonfire.Common.Config.repo().config()[:telemetry_prefix] ++ [:query],
      fn _event, _measurements, meta, _config ->
        if self() == test_pid,
          do: send(test_pid, {:query_from, Enum.map(meta[:stacktrace] || [], &elem(&1, 0))})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach("share-menu-queries") end)

    conn()
    |> get_conn_render("/feed/local")
    |> assert_has("#{@menu} [data-role=qr_link]", count: 2)

    queries = queries_from()

    # the control: the queries are seen, with where they came from
    assert Enum.any?(queries, &(Bonfire.Social.FeedLoader in &1))

    refute Enum.any?(queries, &(Bonfire.UI.Common.QRLinkLive in &1))
    # the menu works out the link itself, with `URIs.canonical_url/1`
    refute Enum.any?(queries, &(Bonfire.UI.Reactions.BoostActionLive in &1 and URIs in &1))
  end

  defp queries_from do
    receive do
      {:query_from, modules} -> [modules | queries_from()]
    after
      0 -> []
    end
  end
end
