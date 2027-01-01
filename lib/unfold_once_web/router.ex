defmodule UnfoldOnceWeb.Router do
  use UnfoldOnceWeb, :router

  @security_headers %{
    "cache-control" => "no-store",
    "content-security-policy" =>
      "default-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'; " <>
        "script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; " <>
        "font-src 'self'; connect-src 'self'; object-src 'none'",
    "cross-origin-opener-policy" => "same-origin",
    "cross-origin-resource-policy" => "same-origin",
    "permissions-policy" => "camera=(), microphone=(), geolocation=(), payment=(), usb=()",
    "referrer-policy" => "no-referrer"
  }

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {UnfoldOnceWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers, @security_headers
  end

  # Health probes intentionally bypass the browser pipeline. They must not
  # create a session cookie or require a CSRF token.
  scope "/", UnfoldOnceWeb do
    get "/livez", HealthController, :live
    get "/readyz", HealthController, :ready
  end

  scope "/", UnfoldOnceWeb do
    pipe_through :browser

    get "/pages/:slug", StaticPageController, :show

    live_session :default do
      live "/", HomeLive.Index, :index
      live "/:id", HomeLive.Show, :show
    end
  end

  # Enable LiveDashboard in development
  if Application.compile_env(:unfold_once, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: UnfoldOnceWeb.Telemetry
    end
  end
end
