defmodule ShareSecretWeb.HealthControllerTest do
  use ShareSecretWeb.ConnCase, async: false

  alias ShareSecret.Repo

  describe "GET /livez" do
    test "returns a no-store liveness response without a session", %{conn: conn} do
      conn = get(conn, "/livez")

      assert conn.status == 200
      assert conn.resp_body == "ok"
      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert get_resp_header(conn, "set-cookie") == []
    end
  end

  describe "GET /readyz" do
    test "returns ready after selecting from the secrets schema", %{conn: conn} do
      conn = get(conn, "/readyz")

      assert conn.status == 200
      assert conn.resp_body == "ready"
      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert get_resp_header(conn, "set-cookie") == []
    end

    test "returns a generic 503 when the secrets schema is unavailable", %{conn: conn} do
      assert {:ok, _result} =
               Repo.query("ALTER TABLE secrets RENAME COLUMN claim_verifier TO old_verifier")

      assert get(conn, "/livez").status == 200
      conn = get(conn, "/readyz")

      assert conn.status == 503
      assert conn.resp_body == "not ready"
      refute conn.resp_body =~ "secrets"
      assert get_resp_header(conn, "cache-control") == ["no-store"]
    end
  end

  test "browser pages include privacy and no-store headers", %{conn: conn} do
    conn = get(conn, "/")

    assert get_resp_header(conn, "cache-control") == ["no-store"]
    assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
  end
end
