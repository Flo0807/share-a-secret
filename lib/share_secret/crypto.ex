defmodule ShareSecret.Crypto do
  @moduledoc """
  Read-only compatibility with legacy AES-128-CBC links.
  """

  @doc """
  Decode a version 0 record. This format has no authentication tag, so
  padding and UTF-8 validation can only reject some incorrect keys.
  """
  def decrypt_legacy(encoded, key) when is_binary(encoded) and byte_size(key) == 32 do
    with {:ok, secret_key} <- Base.decode16(key),
         {:ok, <<iv::binary-16, ciphertext::binary>>} <- Base.decode64(encoded),
         true <- byte_size(ciphertext) > 0 and rem(byte_size(ciphertext), 16) == 0 do
      :crypto.crypto_one_time(:aes_128_cbc, secret_key, iv, ciphertext, false)
      |> unpad()
    else
      _invalid -> :error
    end
  end

  def decrypt_legacy(_encoded, _key), do: :error

  defp unpad(data) do
    padding_size = :binary.last(data)
    size = byte_size(data) - padding_size

    with true <- padding_size in 1..16 and size > 0,
         <<plaintext::binary-size(^size), padding::binary>> <- data,
         true <- padding == :binary.copy(<<padding_size>>, padding_size),
         true <- String.valid?(plaintext) do
      {:ok, plaintext}
    else
      _invalid -> :error
    end
  end
end
