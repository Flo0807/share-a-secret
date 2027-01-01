{:ok, _} = PhoenixTest.Playwright.Supervisor.start_link()

Ecto.Adapters.SQL.Sandbox.mode(UnfoldOnce.Repo, :manual)

Application.put_env(:phoenix_test, :base_url, UnfoldOnceWeb.Endpoint.url())

ExUnit.configure(exclude: [playwright: true])
ExUnit.start()
