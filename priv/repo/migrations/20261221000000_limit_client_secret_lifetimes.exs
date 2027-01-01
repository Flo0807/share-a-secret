defmodule ShareSecret.Repo.Migrations.LimitClientSecretLifetimes do
  use Ecto.Migration

  def change do
    # Earlier writers could cross a second boundary between computing the expiry
    # and inserting a batch. Keep those links readable until they expire.
    create constraint(:secrets, :secrets_v1_lifetime,
             validate: false,
             check: """
             format_version <> 1 OR
             EXTRACT(EPOCH FROM (expires_at - inserted_at)) IN (600, 3600, 43200, 172800, 604800, 1209600)
             """
           )
  end
end
