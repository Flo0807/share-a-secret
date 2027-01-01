defmodule ShareSecret.SecretsTest do
  @moduledoc """
  Provides tests for the Secrets context.
  """
  use ShareSecret.DataCase

  alias ShareSecret.Secrets
  alias ShareSecret.Secrets.Secret

  @legacy_ciphertext "YYdMImPImLplrElMPMSkRsq2BhqxJ2OaiHrpnfCpNrSNV+F9lmLaLCarirlLhE4N"
  @legacy_key "0123456789ABCDEF0123456789ABCDEF"

  describe "get_secret/1" do
    test "returns the secret when it exists" do
      secret = insert(:secret)
      assert Secrets.get_secret(secret.id) == secret
    end

    test "returns nil when the secret doesn't exist" do
      assert Secrets.get_secret(Ecto.UUID.generate()) == nil
    end

    test "returns nil for invalid UUID" do
      assert Secrets.get_secret("not-a-uuid") == nil
    end
  end

  describe "exists?/1" do
    test "returns true when the secret exists" do
      secret = insert(:secret)
      assert Secrets.exists?(secret.id)
    end

    test "returns false when the secret doesn't exist" do
      refute Secrets.exists?(Ecto.UUID.generate())
    end

    test "returns false when the secret is expired or the id is invalid" do
      secret =
        insert(:secret,
          inserted_at: NaiveDateTime.add(naive_now(), -7200),
          expires_at: DateTime.add(now(), -3600)
        )

      refute Secrets.exists?(secret.id)
      refute Secrets.exists?("not-a-uuid")
    end
  end

  describe "reveal_legacy/2" do
    test "reveals and deletes an old secret only once" do
      secret = insert(:secret, secret: @legacy_ciphertext)
      assert {:ok, "Legacy secret 🔐"} = Secrets.reveal_legacy(secret.id, @legacy_key)
      assert Repo.get(Secret, secret.id) == nil
      assert {:error, :not_found} = Secrets.reveal_legacy(secret.id, @legacy_key)
    end

    test "does not consume a legacy secret when decryption fails" do
      secret = insert(:secret, secret: @legacy_ciphertext)
      assert {:error, :not_found} = Secrets.reveal_legacy(secret.id, String.duplicate("0", 32))
      assert Repo.get(Secret, secret.id)
    end

    test "does not reveal expired or client-encrypted secrets" do
      expired =
        insert(:secret,
          inserted_at: NaiveDateTime.add(naive_now(), -7200),
          expires_at: DateTime.add(now(), -3600)
        )

      entry = encrypted_entry()
      assert {:ok, [id]} = Secrets.create_encrypted_secrets([entry], 3600)

      assert {:error, :not_found} = Secrets.reveal_legacy(expired.id, @legacy_key)
      assert {:error, :not_found} = Secrets.reveal_legacy(id, @legacy_key)
    end
  end

  describe "create_encrypted_secrets/2" do
    test "stores only an opaque v1 envelope and verifier" do
      entry = encrypted_entry()

      assert {:ok, [id]} = Secrets.create_encrypted_secrets([entry], 3600)

      stored = Repo.get!(Secret, id)
      assert stored.format_version == 1
      assert stored.secret == nil
      assert stored.encrypted_payload == decode!(entry.payload)
      assert stored.claim_verifier == decode!(entry.claim_verifier)
      assert DateTime.diff(stored.expires_at, now()) in 3599..3600
    end

    test "database rejects malformed or mixed formats independently of the changeset" do
      timestamp = now()

      valid = %Secret{
        inserted_at: DateTime.to_naive(timestamp),
        format_version: 1,
        encrypted_payload: <<1, 0::232>>,
        claim_verifier: :crypto.strong_rand_bytes(32),
        expires_at: DateTime.add(timestamp, 600)
      }

      for invalid <- [
            %{valid | secret: "unexpected"},
            %{valid | format_version: 0},
            %{valid | format_version: 2},
            %{valid | encrypted_payload: <<2, 0::232>>},
            %{valid | encrypted_payload: <<1, 0::224>>},
            %{valid | claim_verifier: <<0::248>>},
            %{valid | expires_at: DateTime.add(timestamp, 1234)},
            %{valid | expires_at: DateTime.add(timestamp, -60)}
          ] do
        assert_raise Ecto.ConstraintError, fn -> Repo.insert!(invalid, mode: :savepoint) end
      end

      assert Repo.aggregate(Secret, :count) == 0
    end

    test "all supported lifetimes are measured from the recorded insertion time" do
      for duration <- [600, 3600, 43_200, 172_800, 604_800, 1_209_600] do
        assert {:ok, [id]} = Secrets.create_encrypted_secrets([encrypted_entry()], duration)
        stored = Repo.get!(Secret, id)

        assert NaiveDateTime.diff(DateTime.to_naive(stored.expires_at), stored.inserted_at) ==
                 duration
      end
    end

    test "creates a maximum-sized batch atomically and preserves order" do
      entries = for _ <- 1..10, do: encrypted_entry()

      assert {:ok, ids} = Secrets.create_encrypted_secrets(entries, 3600)
      assert ids == Enum.map(entries, & &1.id)
      assert Repo.aggregate(Secret, :count) == 10
    end

    test "rejects unsupported counts and expiration values" do
      assert {:error, :invalid} = Secrets.create_encrypted_secrets([], 3600)

      assert {:error, :invalid} =
               Secrets.create_encrypted_secrets(List.duplicate(encrypted_entry(), 11), 3600)

      assert {:error, :invalid} = Secrets.create_encrypted_secrets([encrypted_entry()], 1234)
      assert Repo.aggregate(Secret, :count) == 0
    end

    test "rejects malformed IDs, envelopes, verifiers, and duplicate IDs without partial writes" do
      valid = encrypted_entry()

      invalid_entries = [
        nil,
        "not a record",
        Map.put(valid, :secret, "unexpected"),
        %{valid | payload: encode(<<1, 0::size(65_565 * 8)>>)},
        %{valid | id: String.upcase(valid.id)},
        %{valid | payload: Base.url_encode64(<<2, 0::232>>, padding: false)},
        %{valid | payload: Base.url_encode64(<<1, 0::224>>, padding: false)},
        %{valid | payload: valid.payload <> "="},
        %{valid | claim_verifier: Base.url_encode64(<<0::248>>, padding: false)}
      ]

      for invalid <- invalid_entries do
        assert {:error, :invalid} =
                 Secrets.create_encrypted_secrets([encrypted_entry(), invalid], 3600)
      end

      assert {:error, :invalid} = Secrets.create_encrypted_secrets([valid, valid], 3600)
      assert Repo.aggregate(Secret, :count) == 0
    end

    test "rolls back the whole batch when an id already exists" do
      existing = encrypted_entry()
      assert {:ok, [_]} = Secrets.create_encrypted_secrets([existing], 3600)

      assert {:error, :invalid} =
               Secrets.create_encrypted_secrets(
                 [encrypted_entry(), encrypted_entry(id: existing.id)],
                 3600
               )

      assert Repo.aggregate(Secret, :count) == 1
    end
  end

  describe "claim_encrypted_secret/2" do
    test "returns the opaque envelope and atomically consumes the secret" do
      claim_key = :crypto.strong_rand_bytes(32)
      entry = encrypted_entry(claim_key: claim_key)
      assert {:ok, [id]} = Secrets.create_encrypted_secrets([entry], 3600)

      assert {:ok, %{version: 1, payload: entry.payload}} ==
               Secrets.claim_encrypted_secret(id, encode(claim_key))

      assert Repo.get(Secret, id) == nil
      assert {:error, :not_found} = Secrets.claim_encrypted_secret(id, encode(claim_key))
    end

    test "noncanonical IDs cannot claim a record" do
      key = :crypto.strong_rand_bytes(32)
      entry = encrypted_entry(id: "123e4567-e89b-42d3-a456-426614174000", claim_key: key)
      assert {:ok, [id]} = Secrets.create_encrypted_secrets([entry], 600)
      assert Secrets.available_format(String.upcase(id)) == nil
      assert {:error, :not_found} = Secrets.claim_encrypted_secret(String.upcase(id), encode(key))
      assert {:ok, _} = Secrets.claim_encrypted_secret(id, encode(key))
    end

    test "wrong or malformed claims do not consume the secret" do
      claim_key = :crypto.strong_rand_bytes(32)
      entry = encrypted_entry(claim_key: claim_key)
      assert {:ok, [id]} = Secrets.create_encrypted_secrets([entry], 3600)

      assert {:error, :not_found} =
               Secrets.claim_encrypted_secret(id, encode(:crypto.strong_rand_bytes(32)))

      assert {:error, :not_found} =
               Secrets.claim_encrypted_secret(id, entry.claim_verifier <> "=")

      assert Repo.get(Secret, id)
    end

    test "does not claim expired, legacy, or invalid IDs" do
      claim_key = :crypto.strong_rand_bytes(32)
      verifier = :crypto.hash(:sha256, claim_key)

      timestamp = now()

      expired =
        insert(:encrypted_secret,
          claim_verifier: verifier,
          inserted_at: DateTime.to_naive(DateTime.add(timestamp, -7200)),
          expires_at: DateTime.add(timestamp, -3600)
        )

      legacy = insert(:secret)

      assert {:error, :not_found} = Secrets.claim_encrypted_secret(expired.id, encode(claim_key))
      assert {:error, :not_found} = Secrets.claim_encrypted_secret(legacy.id, encode(claim_key))

      assert {:error, :not_found} =
               Secrets.claim_encrypted_secret("not-a-uuid", encode(claim_key))

      assert Repo.get(Secret, expired.id)
      assert Repo.get(Secret, legacy.id)
    end
  end

  describe "delete_expired_secrets/0" do
    test "deletes only expired secrets" do
      expired =
        insert(:secret,
          inserted_at: NaiveDateTime.add(naive_now(), -7200),
          expires_at: DateTime.add(now(), -3600)
        )

      not_expired = insert(:secret, expires_at: DateTime.add(now(), 3600))

      Secrets.delete_expired_secrets()

      assert Repo.get(Secret, expired.id) == nil
      assert Repo.get(Secret, not_expired.id) != nil
    end
  end

  defp insert(kind, attrs \\ %{})

  defp insert(:secret, attrs) do
    {:ok, secret} =
      attrs
      |> Enum.into(%{
        secret: "some encrypted secret",
        expires_at: DateTime.add(now(), 3600)
      })
      |> then(&struct(Secret, &1))
      |> Repo.insert()

    secret
  end

  defp insert(:encrypted_secret, attrs) do
    {:ok, secret} =
      attrs
      |> Enum.into(%{
        format_version: 1,
        secret: nil,
        encrypted_payload: <<1, 0::232>>,
        claim_verifier: :crypto.strong_rand_bytes(32),
        expires_at: DateTime.add(now(), 3600)
      })
      |> then(&struct(Secret, &1))
      |> Repo.insert()

    secret
  end

  defp encrypted_entry(overrides \\ []) do
    claim_key = Keyword.get(overrides, :claim_key, :crypto.strong_rand_bytes(32))

    defaults = %{
      id: Ecto.UUID.generate(),
      payload: encode(<<1, :crypto.strong_rand_bytes(29)::binary>>),
      claim_verifier: encode(:crypto.hash(:sha256, claim_key))
    }

    overrides
    |> Keyword.drop([:claim_key])
    |> Enum.into(defaults)
  end

  defp encode(value), do: Base.url_encode64(value, padding: false)
  defp decode!(value), do: Base.url_decode64!(value, padding: false)

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second)
  defp naive_now, do: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
end
