defmodule ShareSecretWeb.Browser.AppTest do
  use PhoenixTest.Playwright.Case, async: false
  use ShareSecretWeb, :verified_routes

  alias PlaywrightEx.Frame

  @timeout Application.compile_env(:phoenix_test, [:playwright, :timeout], 5_000)
  @moduletag :playwright

  test "link controls stay within their bounds and a draft can be concealed", %{conn: conn} do
    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: "keep this draft")

    assert element_value(session, "#link-count") == "1"
    assert_has(session, "#link-decrease:disabled")
    assert_has(session, "#link-increase:not([disabled])")
    assert_has(session, "#toggle-visibility[aria-pressed=false]")

    session =
      Enum.reduce(1..9, session, fn _, session ->
        click(session, "#link-increase")
      end)

    assert element_value(session, "#link-count") == "10"
    assert_has(session, "#link-increase:disabled")
    refute_has(session, "#link-decrease:disabled")

    session =
      session
      |> click("#link-decrease")
      |> fill_in("Number of links", with: "1")

    assert element_value(session, "#link-count") == "1"
    assert_has(session, "#link-decrease:disabled")

    session = click(session, "#toggle-visibility")

    assert_has(session, "#toggle-visibility[aria-pressed=true]")
    assert_has(session, "#secret-input[data-concealed=true]")
    assert element_value(session, "#secret-input") == "keep this draft"

    session = click(session, "#toggle-visibility")
    assert_has(session, "#toggle-visibility[aria-pressed=false]")
    assert_has(session, "#secret-input[data-concealed=false]")
    assert element_value(session, "#secret-input") == "keep this draft"
  end

  test "starting another secret clears generated links and returns to the form", %{conn: conn} do
    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: "one-time draft")
      |> fill_in("Number of links", with: "2")
      |> click_button("Generate links")
      |> assert_has("#generated-links-panel:not([hidden])")
      |> assert_has("#link-row-0:not([hidden])")
      |> assert_has("#link-row-1:not([hidden])")

    assert evaluate_js(session, "document.activeElement?.id") == "generated-links-title"

    session = click(session, "#create-another")

    assert_has(session, "#create-secret-form:not([hidden])")
    refute_has(session, "#generated-links-panel:not([hidden])")
    assert element_value(session, "#secret-input") == ""
    assert element_value(session, "#link-0") == ""
    assert element_value(session, "#link-1") == ""
  end

  test "generated links stay on the app origin and reveal only once", %{conn: conn} do
    secret_text = "A secret created in the self-hosted app"

    session =
      conn
      |> visit(~p"/")
      |> assert_has("#product-home")
      |> fill_in("Enter your secret", with: secret_text)
      |> click_button("Generate link")
      |> assert_has("#link-0")

    secret_link = element_value(session, "#link-0")
    uri = URI.parse(secret_link)
    origin = evaluate_js(session, "location.origin")
    origin_uri = URI.parse(origin)

    assert {uri.scheme, uri.host, uri.port} ==
             {origin_uri.scheme, origin_uri.host, origin_uri.port}

    assert uri.query == nil
    assert String.starts_with?(uri.fragment || "", "v1.")

    session =
      session
      |> visit(secret_link)
      |> assert_app_layout()
      |> click_button("Reveal")
      |> assert_has("#secret-output:not([hidden])")

    assert element_value(session, "#secret-text") == secret_text

    session
    |> visit(~p"/")
    |> visit(secret_link)
    |> assert_has("#invalid-link-error")
    |> refute_has("#reveal-secret-button")
  end

  test "the header exposes project details and themes without losing the draft", %{conn: conn} do
    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: "local draft")
      |> click("#show-information-modal")
      |> assert_has("#information_modal[open]", text: "AES-256-GCM")
      |> assert_has("#information_modal", text: "never sent to the server in plain text")
      |> assert_has("#information_modal #encryption-protocol[href$='/docs/client-encryption.md']")
      |> click("#close-information-modal")
      |> refute_has("#information_modal[open]")
      |> click("#theme-picker")
      |> click("#theme-dark")
      |> assert_has("html[data-theme=dark]")

    assert_app_layout(session)
    assert element_value(session, "#secret-input") == "local draft"
  end

  defp assert_app_layout(session) do
    assert evaluate_js(session, "document.title") == "UnfoldOnce"

    session
    |> assert_has("header .brand[aria-label='UnfoldOnce homepage']", text: "UnfoldOnce")
    |> assert_has("header .brand img[src='/images/plane.svg']")
    |> assert_has("#header-github[aria-label='UnfoldOnce on GitHub']")
    |> assert_has("header #header-github[href='https://github.com/Flo0807/share-a-secret']")
    |> assert_has("header #show-information-modal[aria-controls='information_modal']")
    |> assert_has("header #theme-picker")
    |> assert_has(
      "footer #app-website[href='https://unfoldonce.com/'][target='_blank'][rel~='noreferrer']",
      text: "UnfoldOnce"
    )
    |> assert_has("#app-version", text: "v#{Application.spec(:share_secret, :vsn)}")
  end

  defp element_value(session, selector),
    do: evaluate_js(session, "document.querySelector(#{Jason.encode!(selector)}).value")

  defp evaluate_js(session, expression) do
    {:ok, value} = Frame.evaluate(session.frame_id, expression: expression, timeout: @timeout)
    value
  end
end
