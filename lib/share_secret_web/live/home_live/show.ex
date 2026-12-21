defmodule ShareSecretWeb.HomeLive.Show do
  use ShareSecretWeb, :live_view

  alias ShareSecret.Secrets

  @impl Phoenix.LiveView
  def mount(params, _session, socket) do
    {:ok, assign_defaults(socket, params)}
  end

  @impl Phoenix.LiveView
  def handle_event("claim-encrypted-secret", %{"claim_key" => claim_key} = params, socket)
      when is_binary(claim_key) and map_size(params) == 1 do
    case socket.assigns do
      %{mode: :client, id: id} ->
        case Secrets.claim_encrypted_secret(id, claim_key) do
          {:ok, %{version: version, payload: payload}} ->
            {:reply, %{ok: true, version: version, payload: payload}, socket}

          {:error, :not_found} ->
            {:reply, %{ok: false, reason: "invalid_link"}, socket}
        end

      _invalid_mode ->
        {:reply, %{ok: false, reason: "invalid_link"}, socket}
    end
  end

  def handle_event("claim-encrypted-secret", _params, socket) do
    {:reply, %{ok: false, reason: "invalid_link"}, socket}
  end

  def handle_event("reveal-legacy-secret", _params, socket) do
    case socket.assigns do
      %{mode: :legacy, id: id, key: key} ->
        reveal_legacy(socket, id, key)

      _invalid_mode ->
        {:noreply, assign_invalid_link(socket)}
    end
  end

  defp reveal_legacy(socket, id, key) do
    case Secrets.reveal_legacy(id, key) do
      {:ok, secret} -> {:noreply, assign(socket, secret: secret, key: nil)}
      {:error, :not_found} -> {:noreply, assign_invalid_link(socket)}
    end
  end

  attr :value, :string, default: ""

  defp secret_output(assigns) do
    ~H"""
    <.input
      id="secret-text"
      name={nil}
      type="textarea"
      value={@value}
      class="textarea textarea-bordered h-[100px] w-full"
      aria-label={gettext("Revealed secret")}
      autocomplete="off"
      spellcheck="false"
      data-secret-reveal-target="textarea"
      readonly
    />
    <.copy_to_clipboard
      id="copy-secret"
      class="btn btn-neutral mt-6"
      aria-label={gettext("Copy secret")}
      clipboard_element_id="secret-text"
    >
      <:active>
        <div class="text-success flex items-center space-x-2">
          <p>{gettext("Copy secret")}</p>
          <.icon name="hero-clipboard-document-check" />
        </div>
      </:active>
      <:idle>
        <div class="flex items-center space-x-2">
          <p>{gettext("Copy secret")}</p>
          <.icon name="hero-clipboard" />
        </div>
      </:idle>
    </.copy_to_clipboard>
    """
  end

  defp assign_defaults(socket, %{"id" => id} = params) do
    case {Secrets.available_format(id), params["key"]} do
      {1, _} -> assign_client_link(socket, id)
      {0, key} when is_binary(key) and byte_size(key) == 32 -> assign_legacy_link(socket, id, key)
      _invalid -> assign_invalid_link(socket)
    end
  end

  defp assign_defaults(socket, _params), do: assign_invalid_link(socket)

  defp assign_client_link(socket, id) do
    socket
    |> assign(:error, nil)
    |> assign(:secret, nil)
    |> assign(:id, id)
    |> assign(:mode, :client)
  end

  defp assign_legacy_link(socket, id, key) do
    socket
    |> assign(:error, nil)
    |> assign(:secret, nil)
    |> assign(:id, id)
    |> assign(:key, key)
    |> assign(:mode, :legacy)
  end

  defp assign_invalid_link(socket) do
    socket
    |> assign(:mode, :invalid)
    |> assign(:secret, nil)
    |> assign(
      :error,
      gettext(
        "Invalid link. Check that you have entered the correct URL. This may also be an indication that the secret has already been revealed by someone else."
      )
    )
  end
end
