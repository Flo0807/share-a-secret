defmodule ShareSecretWeb.HomeLive.Index do
  use ShareSecretWeb, :live_view

  alias ShareSecret.RateLimiter
  alias ShareSecret.Secrets

  @max_links Secrets.max_links()
  @expiration_options [
    {ngettext("%{count} minute", "%{count} minutes", 10), 60 * 10},
    {ngettext("%{count} hour", "%{count} hours", 1), 60 * 60},
    {ngettext("%{count} hour", "%{count} hours", 12), 60 * 60 * 12},
    {ngettext("%{count} day", "%{count} days", 2), 60 * 60 * 24 * 2},
    {ngettext("%{count} week", "%{count} weeks", 1), 60 * 60 * 24 * 7},
    {ngettext("%{count} week", "%{count} weeks", 2), 60 * 60 * 24 * 14}
  ]
  @expiration_default 60 * 60 * 24 * 2

  @impl Phoenix.LiveView
  def mount(_params, _session, socket) do
    form =
      %{
        "secret" => "",
        "link_count" => "1",
        "expiration" => Integer.to_string(@expiration_default)
      }
      |> to_form(as: :create_links_form)

    {:ok,
     socket
     |> assign(:max_links, @max_links)
     |> assign(:expiration_options, @expiration_options)
     |> assign(:expiration_default, @expiration_default)
     |> assign(:rate_limit_key, rate_limit_key(socket))
     |> assign(:form, form)}
  end

  @impl Phoenix.LiveView
  def handle_event(
        "create-encrypted-secrets",
        %{"entries" => entries, "expiration" => expiration} = params,
        socket
      )
      when is_list(entries) and is_integer(expiration) and
             map_size(params) == 2 do
    with true <- RateLimiter.allow?(socket.assigns.rate_limit_key, rate_limit_cost(entries)),
         {:ok, _ids} <- Secrets.create_encrypted_secrets(entries, expiration) do
      {:reply, %{ok: true}, socket}
    else
      false ->
        {:reply, %{ok: false, reason: "rate_limited"}, socket}

      {:error, :invalid} ->
        {:reply, %{ok: false, reason: "invalid_request"}, socket}
    end
  end

  def handle_event("create-encrypted-secrets", _params, socket) do
    {:reply, %{ok: false, reason: "invalid_request"}, socket}
  end

  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :icon, :string, required: true

  defp count_button(assigns) do
    ~H"""
    <button
      id={@id}
      type="button"
      class="size-10 rounded-[9px] justify-self-center max-[366px]:w-[30px] max-[991px]:w-[34px] enabled:hover:bg-wash enabled:hover:text-accent disabled:text-quiet disabled:opacity-65"
      disabled
      aria-label={@label}
    >
      <.icon name={@icon} class="size-5" />
    </button>
    """
  end

  defp rate_limit_cost(entries), do: entries |> length() |> max(1) |> min(@max_links)

  defp rate_limit_key(socket) do
    identity = trusted_forwarded_for(socket) || peer_address(socket) || "unknown"
    :crypto.hash(:sha256, :erlang.term_to_binary(identity))
  end

  defp trusted_forwarded_for(socket) do
    if Application.get_env(:share_secret, :trust_proxy_headers, false) do
      position = Application.get_env(:share_secret, :forwarded_for_position, -1)

      socket
      |> get_connect_info(:x_headers)
      |> List.wrap()
      |> RateLimiter.forwarded_address(position)
    end
  end

  defp peer_address(socket) do
    case get_connect_info(socket, :peer_data) do
      %{address: address} -> address
      _missing -> nil
    end
  end
end
