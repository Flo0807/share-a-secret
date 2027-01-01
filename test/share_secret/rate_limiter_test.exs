defmodule ShareSecret.RateLimiterTest do
  use ExUnit.Case, async: true

  alias ShareSecret.RateLimiter

  test "uses the configured trusted end of a proxy chain and normalizes addresses" do
    headers = [
      {"x-forwarded-for", "ignored"},
      {"x-forwarded-for", "2001:0db8::1, 192.0.2.2"}
    ]

    assert RateLimiter.forwarded_address(headers, -1) == {192, 0, 2, 2}
    assert RateLimiter.forwarded_address(headers, -2) == {8193, 3512, 0, 0, 0, 0, 0, 1}
    assert RateLimiter.forwarded_address(headers, -3) == nil
    assert RateLimiter.forwarded_address([], -1) == nil
  end

  test "limits the number of created secrets per client window" do
    client_key = :crypto.strong_rand_bytes(32)

    for _attempt <- 1..5 do
      assert RateLimiter.allow?(client_key, 10)
    end

    refute RateLimiter.allow?(client_key, 1)
  end
end
