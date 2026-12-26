defmodule ShareSecret.RuntimeTest do
  use ExUnit.Case, async: true

  alias ShareSecret.Runtime

  @url "ecto://app:p%40ss%3Aword@db.example.org:5432/secrets"

  test "provider SSL requirements enable verified TLS and preserve Ecto options" do
    for option <- ["ssl=true", "sslmode=require", "sslmode=verify-full"] do
      config = Runtime.database_options!(%{"DATABASE_URL" => @url <> "?pool_size=4&#{option}"})
      assert config[:ssl] == true
      assert config[:url] == @url <> "?pool_size=4"
    end
  end

  test "private CA cannot be overridden by a URL or loaded without TLS" do
    env = %{
      "DATABASE_CA_CERT_FILE" => "/run/secrets/ca.crt",
      "DATABASE_URL" => @url <> "?ssl=true"
    }

    assert Runtime.database_options!(env)[:ssl] == [
             cacertfile: "/run/secrets/ca.crt",
             verify: :verify_peer
           ]

    for query <- [
          "",
          "?ssl=false",
          "?ssl=true&ssl=false",
          "?sslmode=prefer",
          "?ssl=true&ssl_opts=no"
        ] do
      assert_raise RuntimeError, ~r/DATABASE_URL/, fn ->
        Runtime.database_options!(%{env | "DATABASE_URL" => @url <> query})
      end
    end
  end

  @tag :tmp_dir
  test "file secrets support trailing newlines, reject collisions and never echo values", %{
    tmp_dir: dir
  } do
    file = Path.join(dir, "db")
    File.write!(file, @url <> "\n")
    assert Runtime.database_options!(%{"DATABASE_URL_FILE" => file}) == [url: @url, ssl: false]
    assert Runtime.secret!(%{"SECRET_KEY_BASE_FILE" => file}, "SECRET_KEY_BASE") == @url

    for env <- [
          %{},
          %{"DATABASE_URL" => ""},
          %{"DATABASE_URL" => @url, "DATABASE_URL_FILE" => file},
          %{"DATABASE_URL" => "ecto://app:private@host/invalid/path"}
        ] do
      error = assert_raise RuntimeError, fn -> Runtime.database_options!(env) end
      refute error.message =~ "private"
      refute error.message =~ "p%40ss"
    end
  end
end
