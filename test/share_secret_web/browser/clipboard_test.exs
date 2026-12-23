defmodule ShareSecretWeb.Browser.ClipboardTest do
  use PhoenixTest.Playwright.Case, async: false
  use ShareSecretWeb, :verified_routes

  alias PlaywrightEx.Frame

  @timeout Application.compile_env(:phoenix_test, [:playwright, :timeout], 5_000)

  @moduletag :playwright

  test "ten links use page scrolling and show the copy tooltip above each button", %{conn: conn} do
    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: "sample")
      |> fill_in("Number of links", with: "10")
      |> click_button("Generate links")
      |> assert_has("#copy-link-9")

    assert {:ok, true} =
             Frame.evaluate(session.frame_id,
               expression: """
               () => {
                 const list = document.querySelector('.result-list')
                 const lastButton = document.querySelector('#copy-link-9')
                 return list.scrollHeight === list.clientHeight &&
                   list.getBoundingClientRect().bottom >= lastButton.getBoundingClientRect().bottom
               }
               """,
               is_function: true,
               timeout: @timeout
             )

    for selector <- ["#copy-link-0", "#copy-link-9"] do
      assert {:ok, _} = Frame.hover(session.frame_id, selector: selector, timeout: @timeout)

      assert {:ok, _} =
               Frame.wait_for_function(session.frame_id,
                 expression: """
                 selector => {
                   const button = document.querySelector(selector)
                   const tooltip = button.parentElement.querySelector('.copy-tooltip')
                   const tip = tooltip.getBoundingClientRect()
                   const box = button.getBoundingClientRect()
                   const center = tip.left + tip.width / 2
                   if (getComputedStyle(tooltip).opacity !== '1' || tip.bottom > box.top ||
                       Math.abs(center - box.left - box.width / 2) > 2) return false

                   // Hit-test the top edge, since a clipped tooltip still has a full bounding box.
                   tooltip.style.pointerEvents = 'auto'
                   const visible = document.elementFromPoint(center, tip.top + 2) === tooltip
                   tooltip.style.removeProperty('pointer-events')
                   return visible
                 }
                 """,
                 is_function: true,
                 arg: selector,
                 timeout: @timeout
               )

      PhoenixTest.Playwright.press(session, selector, "Escape")

      assert {:ok, _} =
               Frame.wait_for_function(session.frame_id,
                 expression: """
                 selector => {
                   const tooltip = document.querySelector(selector).parentElement.querySelector('.copy-tooltip')
                   const style = getComputedStyle(tooltip)
                   return style.opacity === '0' && style.pointerEvents === 'none'
                 }
                 """,
                 is_function: true,
                 arg: selector,
                 timeout: @timeout
               )
    end
  end

  test "copies generated links and revealed secrets", %{conn: conn} do
    secret_text = "This is my super secret message!"

    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: secret_text)
      |> click_button("Generate link")
      |> assert_has("#copy-link-0")

    secret_link = element_value(session, "#link-0")

    session
    |> install_clipboard_mock()
    |> set_copy_duration("#copy-link-0", 2_000)
    |> PhoenixTest.Playwright.press("#copy-link-0", "Enter")
    |> assert_has("#copy-link-0:focus[aria-disabled=true]")
    |> assert_has("#copy-link-0-status[role=status]", text: "Copied to clipboard.")
    |> assert_has("#copy-link-0-active")

    assert copied_text(session) == secret_link
    assert {:ok, _} = wait_for_copy_reset(session, "#copy-link-0")
    assert_has(session, "#copy-link-0-idle")

    session =
      conn
      |> visit(secret_link)
      |> click_button("Reveal")
      |> assert_has("#copy-secret")

    session
    |> install_clipboard_mock()
    |> PhoenixTest.Playwright.press("#copy-secret", "Enter")
    |> assert_has("#copy-secret:focus")
    |> assert_has("#copy-secret-status[role=status]", text: "Copied to clipboard.")
    |> assert_has("#copy-secret-active")

    assert copied_text(session) == secret_text
  end

  test "blocked clipboard access gives visible guidance and keeps the link usable", %{conn: conn} do
    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: "do not announce this")
      |> click_button("Generate link")
      |> assert_has("#copy-link-0")

    {:ok, _} =
      Frame.evaluate(session.frame_id,
        expression: """
        Object.defineProperty(navigator, 'clipboard', {
          configurable: true, value: {writeText: async () => { throw new Error('denied') }}
        })
        """,
        timeout: @timeout
      )

    session
    |> PhoenixTest.Playwright.press("#copy-link-0", "Enter")
    |> assert_has("#copy-link-0-status[role=status]:not(.sr-only)", text: "Copy failed")
    |> assert_has("#copy-link-0:focus")
    |> PhoenixTest.Playwright.press("#copy-link-0", "Shift+Tab")
    |> assert_has("#link-0:focus")
  end

  defp install_clipboard_mock(session) do
    {:ok, _} =
      Frame.evaluate(session.frame_id,
        expression: """
        () => {
          window.copiedText = null
          Object.defineProperty(navigator, "clipboard", {
            configurable: true,
            value: {
              writeText: async text => { window.copiedText = text }
            }
          })
        }
        """,
        is_function: true,
        timeout: @timeout
      )

    session
  end

  defp set_copy_duration(session, selector, duration) do
    {:ok, _} =
      Frame.evaluate(session.frame_id,
        expression:
          "([selector, duration]) => { document.querySelector(selector).dataset.copyDuration = duration }",
        is_function: true,
        arg: [selector, duration],
        timeout: @timeout
      )

    session
  end

  defp copied_text(session) do
    {:ok, text} =
      Frame.evaluate(session.frame_id,
        expression: "() => window.copiedText",
        is_function: true,
        timeout: @timeout
      )

    text
  end

  defp element_value(session, selector) do
    {:ok, value} =
      Frame.evaluate(session.frame_id,
        expression: "selector => document.querySelector(selector).value",
        is_function: true,
        arg: selector,
        timeout: @timeout
      )

    value
  end

  defp wait_for_copy_reset(session, selector) do
    Frame.wait_for_function(session.frame_id,
      expression: "selector => !document.querySelector(selector).hasAttribute('aria-disabled')",
      is_function: true,
      arg: selector,
      timeout: @timeout
    )
  end
end
