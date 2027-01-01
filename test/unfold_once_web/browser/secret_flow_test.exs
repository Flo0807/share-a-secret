defmodule UnfoldOnceWeb.Browser.SecretFlowTest do
  use PhoenixTest.Playwright.Case, async: false
  use UnfoldOnceWeb, :verified_routes

  alias PlaywrightEx.BrowserContext
  alias PlaywrightEx.Frame
  alias UnfoldOnce.Repo
  alias UnfoldOnce.Secrets.Secret

  @timeout Application.compile_env(:phoenix_test, [:playwright, :timeout], 5_000)

  @moduletag :playwright

  test "encrypts in the browser, scrubs the root, and consumes the secret once", %{conn: conn} do
    secret_text = "This is my super secret message!"
    install_websocket_recorder(conn)

    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: secret_text)
      |> click_button("Generate link")
      |> assert_has("#generated-links-panel:not([hidden])")
      |> assert_has("#link-row-0:not([hidden])")

    secret_link = element_value(session, "#link-0")
    uri = URI.parse(secret_link)
    id = String.trim_leading(uri.path, "/")
    root = String.trim_leading(uri.fragment, "v2.")

    assert uri.query == nil
    assert String.starts_with?(uri.fragment, "v2.")
    refute_frames_contain(session, [secret_text, root], "create-encrypted-secrets")
    assert evaluate_js(session, "document.querySelector('#link-0').defaultValue") == ""
    assert evaluate_js(session, "document.querySelector('#secret-input').defaultValue") == ""

    stored = Repo.get!(Secret, id)
    assert stored.format_version == 1
    assert stored.secret == nil
    refute stored.encrypted_payload =~ secret_text

    session =
      session
      |> visit(secret_link)
      |> assert_has("#reveal-secret-root")
      |> assert_has("#reveal-secret-notice:not([hidden])")

    assert evaluate_js(session, "window.location.hash") == ""
    refute_frames_contain(session, [secret_text, root])

    session =
      session
      |> click_button("Reveal")
      |> assert_has("#secret-output:not([hidden])")

    assert element_value(session, "#secret-text") == secret_text
    assert evaluate_js(session, "document.querySelector('#secret-text').defaultValue") == ""
    refute_frames_contain(session, [secret_text, root], "claim-encrypted-secret")
    assert Repo.get(Secret, id) == nil

    session
    |> visit(~p"/")
    |> visit(secret_link)
    |> assert_has("#invalid-link-error")
    |> refute_has("#reveal-secret-button")
  end

  test "a pre-release v1 link survives the rename and can only be claimed with its original version",
       %{conn: conn} do
    # Fixed browser fixture from the pre-rebrand build.
    id = "123e4567-e89b-42d3-a456-426614174000"
    root = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"

    entry = %{
      id: id,
      payload: "Af_-_fz7-vn49_b19B7pLUjNfeoGG5LeWS0G9LnN0eVLIkKFBWoJGRoOd63pv7AVxSLjr-lbF1yQ",
      claim_verifier: "9URLEMHDMbZwI2xKzigZU9UFkK9DQXJZ2Vm5Gd3Lo3s"
    }

    assert {:ok, [^id]} = UnfoldOnce.Secrets.create_encrypted_secrets([entry], 600)
    install_websocket_recorder(conn)
    path = ~p"/#{id}"

    session =
      conn
      |> visit(path <> "#v2." <> root)
      |> click_button("Reveal")
      |> assert_has("#reveal-secret-error:not([hidden])")

    assert Repo.get(Secret, id)

    session =
      session
      |> visit(~p"/")
      |> visit(path <> "#v1." <> root)
      |> click_button("Reveal")
      |> assert_has("#secret-output:not([hidden])")

    assert element_value(session, "#secret-text") == "correct horse battery staple"
    assert evaluate_js(session, "window.location.hash") == ""

    refute_frames_contain(
      session,
      [root, "correct horse battery staple"],
      "claim-encrypted-secret"
    )

    refute Repo.get(Secret, id)
  end

  test "multiple links have independent roots and can be revealed independently", %{conn: conn} do
    secret_text = "Shared secret across multiple links"

    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: secret_text)
      |> fill_in("Number of links", with: "3")
      |> click_button("Generate links")
      |> assert_has("#link-row-0:not([hidden])")
      |> assert_has("#link-row-1:not([hidden])")
      |> assert_has("#link-row-2:not([hidden])")

    links = for index <- 0..2, do: element_value(session, "#link-#{index}")
    assert length(Enum.uniq(links)) == 3
    assert length(links |> Enum.map(&URI.parse(&1).fragment) |> Enum.uniq()) == 3

    for link <- links do
      session =
        session
        |> visit(link)
        |> click_button("Reveal")
        |> assert_has("#secret-output:not([hidden])")

      assert element_value(session, "#secret-text") == secret_text
    end
  end

  test "a modified fragment fails without consuming the valid link", %{conn: conn} do
    install_websocket_recorder(conn)

    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: "tamper-resistant")
      |> click_button("Generate link")
      |> assert_has("#link-row-0:not([hidden])")

    valid_link = element_value(session, "#link-0")
    %URI{fragment: "v2." <> root} = uri = URI.parse(valid_link)
    <<first, tail::binary>> = root
    replacement = if first == ?A, do: ?B, else: ?A
    wrong_link = URI.to_string(%{uri | fragment: "v2." <> <<replacement>> <> tail})

    session
    |> visit(wrong_link)
    |> click_button("Reveal")
    |> assert_has("#reveal-secret-error:not([hidden])")
    |> refute_has("#reveal-secret-notice:not([hidden])")

    session =
      session
      |> visit(valid_link)
      |> assert_has("#reveal-secret-button:enabled")
      |> click_button("Reveal")
      |> assert_has("#secret-output:not([hidden])")

    assert element_value(session, "#secret-text") == "tamper-resistant"
    assert evaluate_js(session, "window.location.hash") == ""
    refute_frames_contain(session, ["tamper-resistant", root], "claim-encrypted-secret")
  end

  test "a corrupted record is consumed without displaying unauthenticated text", %{conn: conn} do
    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: "authenticate before displaying")
      |> click_button("Generate link")
      |> assert_has("#link-row-0:not([hidden])")

    link = element_value(session, "#link-0")
    id = String.trim_leading(URI.parse(link).path, "/")
    stored = Repo.get!(Secret, id)

    stored
    |> Ecto.Changeset.change(encrypted_payload: <<1, 0::232>>)
    |> Repo.update!()

    session
    |> visit(link)
    |> click_button("Reveal")
    |> assert_has("#reveal-secret-error:not([hidden])")
    |> assert_has("#reveal-secret-button:disabled")
    |> refute_has("#secret-output:not([hidden])")

    assert element_value(session, "#secret-text") == ""
    assert Repo.get(Secret, id) == nil
  end

  test "a missing or malformed fragment stays local and leaves the record intact", %{conn: conn} do
    install_websocket_recorder(conn)

    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: "still available")
      |> click_button("Generate link")
      |> assert_has("#link-row-0:not([hidden])")

    uri = URI.parse(element_value(session, "#link-0"))
    id = String.trim_leading(uri.path, "/")

    for fragment <- ["v2.invalid-root", "v3." <> String.slice(uri.fragment, 3..-1//1), nil] do
      session
      |> visit(~p"/")
      |> visit(URI.to_string(%{uri | fragment: fragment}))
      |> assert_has("#reveal-secret-error:not([hidden])")
      |> assert_has("#reveal-secret-button:disabled")

      assert evaluate_js(session, "window.location.hash") == ""
      refute_frames_contain(session, ["invalid-root", "claim-encrypted-secret"])
      assert Repo.get(Secret, id)
    end
  end

  test "rejects oversized UTF-8 input without truncation and accepts a full batch", %{conn: conn} do
    install_websocket_recorder(conn)
    text = String.duplicate("🔐", 16_384)
    oversized = text <> "x"

    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: oversized)
      |> click_button("Generate link")
      |> assert_has("#secret-input:invalid")

    assert element_value(session, "#secret-input") == oversized

    refute evaluate_js(
             session,
             "Array.from(new FormData(document.querySelector('#create-secret-form')).values()).includes(document.querySelector('#secret-input').value)"
           )

    refute_frames_contain(session, ["create-encrypted-secrets", "🔐"])

    session =
      session
      |> fill_in("Enter your secret", with: text)
      |> fill_in("Number of links", with: "10")
      |> click_button("Generate links")
      |> assert_has("#link-row-9:not([hidden])")

    assert element_value(session, "#secret-input") == ""
    refute_frames_contain(session, ["🔐"], "create-encrypted-secrets")
    assert Repo.aggregate(Secret, :count) == 10

    link = element_value(session, "#link-9")

    session
    |> visit(link)
    |> click_button("Reveal")
    |> assert_has("#secret-output:not([hidden])")

    assert element_value(session, "#secret-text") == text
  end

  test "without Web Crypto the form stays disabled", %{conn: conn} do
    {:ok, _} =
      BrowserContext.add_init_script(conn.context_id,
        source: "Object.defineProperty(window.crypto, 'subtle', {value: undefined})",
        timeout: @timeout
      )

    conn
    |> visit(~p"/")
    |> assert_has("#create-secret-error:not([hidden])")
    |> assert_has("#secret-input:disabled")
    |> assert_has("#create-secret-submit:disabled")
  end

  test "native validation prevents empty or out-of-range creation", %{conn: conn} do
    session =
      conn
      |> visit(~p"/")
      |> click_button("Generate link")

    assert_has(session, "#create-secret-form:not([hidden])")
    refute_has(session, "#generated-links-panel:not([hidden])")

    session = fill_in(session, "Enter your secret", with: "test secret")

    Frame.evaluate(session.frame_id,
      expression: """
      () => {
        const input = document.querySelector('#link-count')
        input.value = 0
      }
      """,
      is_function: true,
      timeout: @timeout
    )

    session
    |> click_button("Generate link")
    |> assert_has("#create-secret-form:not([hidden])")
    |> refute_has("#generated-links-panel:not([hidden])")
  end

  test "round trips Unicode and HTML-like text as a textarea value", %{conn: conn} do
    secret_text = "🔐 Special: <script>alert('no')</script>\nGrüße & goodbye"

    session =
      conn
      |> visit(~p"/")
      |> fill_in("Enter your secret", with: secret_text)
      |> click_button("Generate link")
      |> assert_has("#link-row-0:not([hidden])")

    link = element_value(session, "#link-0")

    session =
      session
      |> visit(link)
      |> click_button("Reveal")
      |> assert_has("#secret-output:not([hidden])")

    assert element_value(session, "#secret-text") == secret_text
    refute_has(session, "script:not([src])")
  end

  defp install_websocket_recorder(conn) do
    {:ok, _} =
      BrowserContext.add_init_script(conn.context_id,
        source: """
        window.__sentWebSocketFrames = []
        const originalSend = WebSocket.prototype.send

        WebSocket.prototype.send = function (data) {
          if (typeof data === 'string') {
            window.__sentWebSocketFrames.push(data)
          } else if (data instanceof ArrayBuffer) {
            window.__sentWebSocketFrames.push(new TextDecoder().decode(data))
          } else if (ArrayBuffer.isView(data)) {
            window.__sentWebSocketFrames.push(new TextDecoder().decode(data))
          }

          return originalSend.call(this, data)
        }
        """,
        timeout: @timeout
      )

    conn
  end

  defp refute_frames_contain(session, secrets, expected_event \\ "phx_join") do
    frames = evaluate_js(session, "window.__sentWebSocketFrames || []")

    assert Enum.any?(frames, &String.contains?(&1, expected_event))

    for secret <- secrets do
      refute Enum.any?(frames, &String.contains?(&1, secret))
    end
  end

  defp element_value(session, selector) do
    evaluate_js(session, "document.querySelector(#{Jason.encode!(selector)}).value")
  end

  defp evaluate_js(session, expression) do
    {:ok, value} = Frame.evaluate(session.frame_id, expression: expression, timeout: @timeout)
    value
  end
end
