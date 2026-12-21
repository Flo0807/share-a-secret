defmodule ShareSecretWeb.HomeLiveTest do
  use ShareSecretWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias ShareSecret.Repo
  alias ShareSecret.Secrets
  alias ShareSecret.Secrets.Secret

  test "secret pages use restrictive browser and cache headers", %{conn: conn} do
    conn = get(conn, ~p"/")

    assert ["no-store"] = get_resp_header(conn, "cache-control")
    assert ["no-referrer"] = get_resp_header(conn, "referrer-policy")
    assert [csp] = get_resp_header(conn, "content-security-policy")
    assert csp =~ "script-src 'self'"
    assert csp =~ "object-src 'none'"
    assert csp =~ "frame-ancestors 'none'"
  end

  test "rejects oversized HTTP bodies before routing", %{conn: conn} do
    assert_error_sent 413, fn ->
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/", Jason.encode!(%{"data" => String.duplicate("x", 1_000_000)}))
    end
  end

  test "Phoenix filters claim material and legacy credentials in event logs" do
    params = %{
      "key" => "legacy",
      "claim_key" => "claim",
      "entries" => [%{"payload" => "ciphertext", "claim_verifier" => "verifier"}]
    }

    assert Phoenix.Logger.filter_values(params) == %{
             "key" => "[FILTERED]",
             "claim_key" => "[FILTERED]",
             "entries" => [%{"payload" => "[FILTERED]", "claim_verifier" => "[FILTERED]"}]
           }
  end

  test "creation UI is fail-closed and never submits the plaintext form", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#create-secret-root[phx-hook='SecretCreate'][phx-update='ignore']")
    assert has_element?(view, "#create-secret-form:not([phx-submit]):not([phx-change])")
    assert has_element?(view, "#secret-input[disabled]:not([name])")
    assert has_element?(view, "#create-secret-submit[type='submit'][disabled]")
    assert has_element?(view, "#generated-links-panel[hidden]")
  end

  test "creation accepts only exact opaque entries and does not render them", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    entry = encrypted_entry()

    render_hook(view, "create-encrypted-secrets", %{
      "entries" => [entry],
      "expiration" => 3600
    })

    assert_reply(view, %{ok: true})
    stored = Repo.get!(Secret, entry["id"])
    assert stored.secret == nil
    assert stored.encrypted_payload == decode!(entry["payload"])
    refute has_element?(view, "[value='#{entry["payload"]}']")

    render_hook(view, "create-encrypted-secrets", %{
      "entries" => [Map.put(encrypted_entry(), "root", "must-not-cross-server")],
      "expiration" => 3600
    })

    assert_reply(view, %{ok: false, reason: "invalid_request"})
  end

  test "limits creation across LiveView sessions from the same address", %{conn: conn} do
    conn = put_private(conn, :live_view_connect_info, %{peer_data: %{address: {192, 0, 2, 77}}})
    {:ok, view, _html} = live(conn, ~p"/")

    for _ <- 1..5 do
      entries = for _ <- 1..10, do: encrypted_entry()
      render_hook(view, "create-encrypted-secrets", %{"entries" => entries, "expiration" => 600})
      assert_reply(view, %{ok: true})
    end

    {:ok, next_view, _html} = live(conn, ~p"/")

    render_hook(next_view, "create-encrypted-secrets", %{
      "entries" => [encrypted_entry()],
      "expiration" => 600
    })

    assert_reply(next_view, %{ok: false, reason: "rate_limited"})
    assert Repo.aggregate(Secret, :count) == 50
  end

  test "client reveal replies with ciphertext only and consumes exactly once", %{conn: conn} do
    claim_key = :crypto.strong_rand_bytes(32)
    entry = encrypted_entry(claim_key)
    payload = entry["payload"]
    assert {:ok, [id]} = Secrets.create_encrypted_secrets([entry], 3600)
    {:ok, view, _html} = live(conn, ~p"/#{id}")

    assert has_element?(view, "#reveal-secret-root[phx-hook='SecretReveal'][phx-update='ignore']")
    assert has_element?(view, "#reveal-secret-notice[hidden]")
    assert has_element?(view, "#reveal-secret-error[hidden]")
    assert has_element?(view, "#reveal-secret-button[disabled]")
    assert has_element?(view, "#secret-output[hidden] #secret-text[readonly]:not([name])")

    render_hook(view, "claim-encrypted-secret", %{"claim_key" => encode(claim_key)})
    assert_reply(view, %{ok: true, version: 1, payload: ^payload})
    assert Repo.get(Secret, id) == nil

    render_hook(view, "claim-encrypted-secret", %{"claim_key" => encode(claim_key)})
    assert_reply(view, %{ok: false, reason: "invalid_link"})
  end

  test "a wrong claim does not consume the secret", %{conn: conn} do
    claim_key = :crypto.strong_rand_bytes(32)
    entry = encrypted_entry(claim_key)
    assert {:ok, [id]} = Secrets.create_encrypted_secrets([entry], 3600)
    {:ok, view, _html} = live(conn, ~p"/#{id}")

    render_hook(view, "claim-encrypted-secret", %{
      "claim_key" => encode(:crypto.strong_rand_bytes(32))
    })

    assert_reply(view, %{ok: false, reason: "invalid_link"})
    assert Repo.get(Secret, id)
  end

  test "a query parameter cannot force a v1 secret into legacy mode", %{conn: conn} do
    entry = encrypted_entry()
    assert {:ok, [id]} = Secrets.create_encrypted_secrets([entry], 3600)

    {:ok, view, _html} = live(conn, ~p"/#{id}?key=attacker-added")

    assert has_element?(view, "#reveal-secret-root")
    refute has_element?(view, "#reveal-legacy-secret-button")
  end

  test "legacy query-key links remain revealable during migration", %{conn: conn} do
    secret =
      Repo.insert!(%Secret{
        secret: "YYdMImPImLplrElMPMSkRsq2BhqxJ2OaiHrpnfCpNrSNV+F9lmLaLCarirlLhE4N",
        expires_at:
          DateTime.utc_now() |> DateTime.add(3600, :second) |> DateTime.truncate(:second)
      })

    {:ok, view, _html} = live(conn, ~p"/#{secret.id}?key=0123456789ABCDEF0123456789ABCDEF")
    assert has_element?(view, "#reveal-legacy-secret-button")

    view |> element("#reveal-legacy-secret-button") |> render_click()

    assert has_element?(view, "#secret-text", "Legacy secret 🔐")
    assert Repo.get(Secret, secret.id) == nil
  end

  defp encrypted_entry(claim_key \\ :crypto.strong_rand_bytes(32)) do
    %{
      "id" => Ecto.UUID.generate(),
      "payload" => encode(<<1, :crypto.strong_rand_bytes(29)::binary>>),
      "claim_verifier" => encode(:crypto.hash(:sha256, claim_key))
    }
  end

  defp encode(value), do: Base.url_encode64(value, padding: false)
  defp decode!(value), do: Base.url_decode64!(value, padding: false)
end
