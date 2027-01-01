defmodule UnfoldOnce.Repo do
  use Ecto.Repo,
    otp_app: :unfold_once,
    adapter: Ecto.Adapters.Postgres
end
