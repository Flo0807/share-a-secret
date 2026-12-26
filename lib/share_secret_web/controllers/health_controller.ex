defmodule ShareSecretWeb.HealthController do
  use ShareSecretWeb, :controller

  alias ShareSecret.Repo

  @query_timeout 500
  @readiness_query "SELECT format_version, encrypted_payload, claim_verifier FROM public.secrets LIMIT 0"

  def live(conn, _params) do
    send_health_response(conn, :ok, "ok")
  end

  def ready(conn, _params) do
    if database_ready?() do
      send_health_response(conn, :ok, "ready")
    else
      # Keep the response deliberately generic. Database and schema details
      # belong in server-side diagnostics, never in a public probe response.
      send_health_response(conn, :service_unavailable, "not ready")
    end
  end

  defp database_ready? do
    # Do not let a saturated or disconnected pool queue the probe past its deadline.
    match?({:ok, _}, Repo.query(@readiness_query, [], timeout: @query_timeout, queue: false))
  rescue
    DBConnection.ConnectionError -> false
    ArgumentError -> false
  end

  defp send_health_response(conn, status, body) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_content_type("text/plain")
    |> send_resp(status, body)
  end
end
