defmodule ShareSecret.ConcurrentClaimTest do
  use ExUnit.Case, async: false

  import Ecto.Query

  alias Ecto.Adapters.SQL.Sandbox
  alias ShareSecret.Repo
  alias ShareSecret.Secrets
  alias ShareSecret.Secrets.Secret

  test "exactly one claimant succeeds on independent PostgreSQL connections" do
    id = Ecto.UUID.generate()
    key = :crypto.strong_rand_bytes(32)
    payload = encode(<<1, 0::232>>)
    entry = %{id: id, payload: payload, claim_verifier: encode(:crypto.hash(:sha256, key))}

    # A shared sandbox connection would serialize both queries before reaching PostgreSQL.
    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn -> Repo.delete_all(from s in Secret, where: s.id == ^id) end)
    end)

    assert {:ok, [^id]} =
             Sandbox.unboxed_run(Repo, fn -> Secrets.create_encrypted_secrets([entry], 600) end)

    parent = self()

    tasks =
      for _ <- 1..2 do
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            send(parent, {:ready, self()})

            receive do
              :claim -> Secrets.claim_encrypted_secret(id, encode(key))
            end
          end)
        end)
      end

    for %{pid: pid} <- tasks, do: assert_receive({:ready, ^pid}, 5_000)
    for task <- tasks, do: send(task.pid, :claim)

    results = Task.await_many(tasks)
    assert {:ok, %{version: 1, payload: payload}} in results
    assert {:error, :not_found} in results
  end

  defp encode(value), do: Base.url_encode64(value, padding: false)
end
