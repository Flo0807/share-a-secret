import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/unfold_once start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :unfold_once, UnfoldOnceWeb.Endpoint, server: true
end

config :unfold_once,
       :static_pages,
       UnfoldOnce.StaticPages.load!(System.get_env("STATIC_PAGES_DIR"))

if config_env() == :prod do
  env = System.get_env()
  database = UnfoldOnce.Runtime.database_options!(env)
  secret_key_base = UnfoldOnce.Runtime.secret!(env, "SECRET_KEY_BASE")
  maybe_ipv6 = if env["ECTO_IPV6"] in ~w(true 1), do: [:inet6], else: []

  config :unfold_once,
         UnfoldOnce.Repo,
         database ++
           [pool_size: String.to_integer(env["POOL_SIZE"] || "10"), socket_options: maybe_ipv6]

  host = System.get_env("PHX_HOST") || "example.com"
  port = String.to_integer(System.get_env("PORT") || "4000")

  trust_proxy_headers? = System.get_env("TRUST_PROXY_HEADERS") in ~w(true 1)

  config :unfold_once, :trust_proxy_headers, trust_proxy_headers?
  # Fly appends the app address after the client address in X-Forwarded-For.
  config :unfold_once,
         :forwarded_for_position,
         if(System.get_env("FLY_APP_NAME"), do: -2, else: -1)

  config :unfold_once, UnfoldOnceWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: port
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :unfold_once, UnfoldOnceWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
end
