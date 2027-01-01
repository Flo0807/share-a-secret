defmodule UnfoldOnceWeb.Browser.A11yTest do
  use PhoenixTest.Playwright.Case, async: false
  use UnfoldOnceWeb, :verified_routes

  alias PhoenixTest.Playwright
  alias PlaywrightEx.Frame

  @timeout Application.compile_env(:phoenix_test, [:playwright, :timeout], 5_000)

  @moduletag :playwright

  test "index page has no accessibility violations", %{conn: conn} do
    conn
    |> visit(~p"/")
    |> assert_a11y()
  end

  test "the app is accessible in both themes and the information modal", %{conn: conn} do
    conn
    |> visit(~p"/")
    |> assert_has("#product-home #secret-input:enabled")
    |> assert_a11y()
    |> Playwright.press("#show-information-modal", "Enter")
    |> assert_has("#information_modal[open] #close-information-modal:focus")
    |> assert_a11y()
    |> Playwright.press("#close-information-modal", "Escape")
    |> assert_has("#show-information-modal:focus")
    |> Playwright.press("#theme-picker", "Enter")
    |> assert_has("#theme-system[aria-pressed=true]")
    |> assert_a11y()
    |> Playwright.press("#theme-dark", "Enter")
    |> assert_has("html[data-theme=dark]")
    |> assert_a11y()
  end

  test "demo pages are accessible from a separate row at the end of the document", %{conn: conn} do
    original = UnfoldOnce.StaticPages.all()
    on_exit(fn -> Application.put_env(:unfold_once, :static_pages, original) end)
    Application.put_env(:unfold_once, :static_pages, UnfoldOnce.StaticPages.load!("demo/pages"))

    session =
      conn
      |> visit(~p"/")
      |> assert_has("#static-pages #static-page-legal[target='_blank']")
      |> assert_has("#static-pages #static-page-privacy[target='_blank']")
      |> assert_a11y()

    assert_bottom_navigation(session)

    session
    |> visit(~p"/pages/legal")
    |> assert_has("#static-page-legal[aria-current='page']")
    |> assert_a11y()
    |> click_link("Privacy Policy")
    |> assert_has("#static-page-privacy[aria-current='page']")
    |> assert_a11y()
    |> Playwright.press("#theme-picker", "Enter")
    |> Playwright.press("#theme-dark", "Enter")
    |> assert_has("html[data-theme=dark]")
    |> assert_a11y()
    |> assert_bottom_navigation()
  end

  test "keyboard users can follow generated links, the reveal warning and the result", %{
    conn: conn
  } do
    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: "keyboard test")
      |> fill_in("Number of links", with: "2")
      |> Playwright.press("#create-secret-submit", "Enter")
      |> assert_has("#generated-links-title:focus")
      |> assert_has("#link-0[aria-label='Secret link 1']")
      |> assert_has("#copy-link-1[aria-label='Copy link 2']")
      |> assert_a11y()

    {:ok, link} =
      Frame.evaluate(session.frame_id,
        expression: "document.querySelector('#link-0').value",
        timeout: @timeout
      )

    session
    |> visit(URI.to_string(%{URI.parse(link) | fragment: nil}))
    |> assert_has("#reveal-secret-error[role=alert]:not([hidden])")
    |> assert_a11y()
    |> visit(link)
    |> assert_has("#reveal-secret-button:enabled[aria-describedby=reveal-secret-notice]")
    |> assert_a11y()
    |> Playwright.press("#reveal-secret-button", "Enter")
    |> assert_has("#secret-output:focus[role=region]")
    |> Playwright.press("#secret-output", "Tab")
    |> assert_has("#secret-text:focus")
    |> assert_a11y()
    |> visit(~p"/")
    |> visit(link)
    |> assert_has("#invalid-link-error[role=alert]")
    |> assert_a11y()
  end

  defp assert_bottom_navigation(session) do
    assert {:ok, true} =
             Frame.evaluate(session.frame_id,
               expression: """
               (() => {
                 const nav = document.querySelector('#static-pages').getBoundingClientRect()
                 const footer = document.querySelector('footer').getBoundingClientRect()
                 return nav.top >= footer.bottom &&
                   Math.abs(nav.bottom + scrollY - document.documentElement.scrollHeight) < 1
               })()
               """,
               timeout: @timeout
             )
  end

  defp assert_a11y(session) do
    Frame.evaluate(session.frame_id, expression: A11yAudit.JS.axe_core(), timeout: @timeout)

    {:ok, json} = Frame.evaluate(session.frame_id, expression: "axe.run()", timeout: @timeout)

    json
    |> A11yAudit.Results.from_json()
    |> A11yAudit.Assertions.assert_no_violations()

    session
  end
end
