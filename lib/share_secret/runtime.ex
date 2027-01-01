defmodule ShareSecret.Runtime do
  @moduledoc """
  Reads the deployment settings shared by the web and migration releases.
  """

  def secret!(env, name) do
    value =
      case {env[name], env[name <> "_FILE"]} do
        {nil, path} when is_binary(path) -> path |> File.read!() |> String.trim_trailing()
        {value, nil} when is_binary(value) -> value
        _ -> raise "Set exactly one of #{name} or #{name}_FILE"
      end

    if String.trim(value) == "", do: raise("#{name} must not be empty")
    value
  end

  def database_options!(env) do
    uri = env |> secret!("DATABASE_URL") |> URI.parse()

    validate_database_url!(uri)

    {tls, options} =
      (uri.query || "")
      |> URI.query_decoder()
      |> Enum.split_with(fn {key, _} -> key in ["ssl", "sslmode"] end)

    if Enum.any?(options, fn {key, _} ->
         key in ["ssl_opts", "sslrootcert", "sslcert", "sslkey"]
       end) do
      raise "Use DATABASE_CA_CERT_FILE instead of certificate options in DATABASE_URL"
    end

    ssl = tls_options(tls_enabled?(tls), env["DATABASE_CA_CERT_FILE"])
    query = if options != [], do: URI.encode_query(options)
    [url: URI.to_string(%{uri | query: query}), ssl: ssl]
  end

  defp validate_database_url!(uri) do
    unless uri.host not in [nil, ""] and is_nil(uri.fragment) and
             Regex.match?(~r{^/[^/]+$}, uri.path || "") do
      raise "DATABASE_URL must contain a hostname and a database name. Encode credentials."
    end
  end

  defp tls_options(enabled, nil), do: enabled
  defp tls_options(true, path) when path != "", do: [cacertfile: path, verify: :verify_peer]

  defp tls_options(_, _) do
    raise "DATABASE_CA_CERT_FILE requires a file path and ssl=true in DATABASE_URL"
  end

  defp tls_enabled?([]), do: false
  defp tls_enabled?([{"ssl", "true"}]), do: true
  defp tls_enabled?([{"ssl", "false"}]), do: false
  defp tls_enabled?([{"sslmode", mode}]) when mode in ["require", "verify-full"], do: true
  defp tls_enabled?([{"sslmode", "disable"}]), do: false

  defp tls_enabled?(_) do
    raise "Use a single explicit TLS setting such as ssl=true in DATABASE_URL"
  end
end
