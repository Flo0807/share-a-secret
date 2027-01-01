defmodule UnfoldOnceWeb.StaticPageControllerTest do
  use UnfoldOnceWeb.ConnCase, async: false

  alias UnfoldOnce.StaticPages

  @moduletag :tmp_dir

  setup do
    original = StaticPages.all()
    on_exit(fn -> Application.put_env(:unfold_once, :static_pages, original) end)
  end

  test "no navigation or published pages without configuration", %{conn: conn} do
    configure_pages(nil)

    assert Enum.empty?(LazyHTML.query(document(conn, ~p"/"), "#static-pages"))
    assert conn |> get(~p"/pages/privacy") |> response(404)
  end

  test "only configured pages appear at the bottom, outside the attribution", %{
    conn: conn,
    tmp_dir: dir
  } do
    File.write!(Path.join(dir, "terms-of-use.md"), "# Terms of use\n\nOur **terms**.")
    File.write!(Path.join(dir, "contact.md"), "# Contact us\r\n\r\nGet in touch.")
    File.write!(Path.join(dir, "draft.md.bak"), "# Draft")
    File.write!(Path.join(dir, ".hidden.md"), "# Hidden")
    File.mkdir!(Path.join(dir, "private.md"))
    configure_pages(dir)

    for path <- [~p"/", ~p"/#{Ecto.UUID.generate()}", ~p"/pages/contact"] do
      html = document(conn, path)
      assert [_] = LazyHTML.query(html, "footer #app-version") |> Enum.to_list()
      links = LazyHTML.query(html, "body > #static-pages a")
      assert LazyHTML.attribute(links, "href") == ["/pages/contact", "/pages/terms-of-use"]
      assert Enum.map(links, &String.trim(LazyHTML.text(&1))) == ["Contact us", "Terms of use"]
    end

    assert conn |> get(~p"/pages/draft") |> response(404)
  end

  test "renders sanitized Markdown from startup with an escaped title", %{
    conn: conn,
    tmp_dir: dir
  } do
    file = Path.join(dir, "privacy.md")

    File.write!(file, """
    # Privacy & <b>cookies</b>

    ## Preferences

    Your **theme** is saved [locally](/pages/storage).

    <script>alert('no')</script>

    [unsafe](javascript:alert)
    """)

    configure_pages(dir)
    File.rm!(file)

    conn
    |> visit(~p"/pages/privacy")
    |> assert_has("#static-page h1", text: "Privacy & <b>cookies</b>")
    |> assert_has("#static-page h2", text: "Preferences")
    |> assert_has("#static-page strong", text: "theme")
    |> assert_has("#static-page a[href='/pages/storage']")
    |> assert_has("#static-page-privacy[aria-current='page']")
    |> assert_has("#back-home[href='/']")
    |> refute_has("#static-page script, #static-page b, #static-page a[href^='javascript:']")
  end

  test "reports a missing page title at startup", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "untitled.md"), "No heading")
    assert_raise ArgumentError, ~r/untitled.md/, fn -> StaticPages.load!(dir) end
  end

  # The root layout sits outside the LiveView's test DOM.
  defp document(conn, path) do
    conn |> get(path) |> html_response(200) |> LazyHTML.from_document()
  end

  defp configure_pages(dir) do
    Application.put_env(:unfold_once, :static_pages, StaticPages.load!(dir))
  end
end
