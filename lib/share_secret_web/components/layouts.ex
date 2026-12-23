defmodule ShareSecretWeb.Layouts do
  use ShareSecretWeb, :html

  embed_templates "layouts/*"

  attr :flash, :map, required: true
  attr :page, :atom, values: [:home, :recipient], required: true
  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header id="top" class="site-header page-width">
      <.brand home={@page == :home} />
      <nav class="flex items-center" aria-label={gettext("Main navigation")}>
        <.link
          id="header-github"
          href="https://github.com/Flo0807/share-a-secret"
          target="_blank"
          rel="noopener noreferrer"
          class="icon-action"
          aria-label={gettext("GitHub")}
          title={gettext("share-a-secret on GitHub")}
        >
          <.github_icon class="size-5 fill-current" />
        </.link>
        <button
          id="show-information-modal"
          type="button"
          class="icon-action"
          aria-label={gettext("More information")}
          title={gettext("How it works")}
          aria-haspopup="dialog"
          aria-controls="information_modal"
          commandfor="information_modal"
          command="show-modal"
        >
          <.icon name="hero-information-circle" class="size-6" />
        </button>
        <.theme_picker />
      </nav>
    </header>
    <main>
      <%= if @page == :recipient do %>
        <div class="recipient">
          <section class="paper-panel recipient-panel">
            {render_slot(@inner_block)}
            <.link href={~p"/"} class="text-link mt-7 inline-flex items-center gap-2">
              <.icon name="hero-arrow-left-mini" class="size-4" /> {gettext("Share a new secret")}
            </.link>
          </section>
        </div>
      <% else %>
        {render_slot(@inner_block)}
      <% end %>
    </main>
    <footer class="text-[14px] text-quiet flex flex-wrap items-center justify-center gap-2 pt-6 pb-9">
      {gettext("Powered by")}
      <.link
        id="app-github"
        href="https://github.com/Flo0807/share-a-secret"
        target="_blank"
        rel="noopener noreferrer"
        class="inline-flex items-center gap-1.5 font-semibold hover:text-accent hover:underline-offset-[3px] hover:underline hover:transition-colors"
        aria-label={gettext("share-a-secret on GitHub")}
      >
        <.github_icon class="size-4 fill-current" /> share-a-secret
      </.link>
      <span aria-hidden="true">·</span>
      <span id="app-version">v{Application.spec(:share_secret, :vsn)}</span>
    </footer>
    <.information_modal />
    """
  end

  defp theme_picker(assigns) do
    ~H"""
    <div class="relative">
      <button
        type="button"
        id="theme-picker"
        class="icon-action"
        aria-label={gettext("Theme")}
        popovertarget="themes"
      >
        <.icon name="hero-sun" class="day-icon size-[22px]" />
        <.icon name="hero-moon" class="night-icon size-[22px]" />
      </button>
      <div class="site-popup" id="themes" popover="auto">
        <button
          :for={
            {theme, value, icon, name} <- [
              {"system", "", "hero-computer-desktop", gettext("System")},
              {"light", "light", "hero-sun", gettext("Light")},
              {"dark", "dark", "hero-moon", gettext("Dark")}
            ]
          }
          type="button"
          id={"theme-#{theme}"}
          data-set-theme={value}
          data-act-attribute="aria-pressed:true"
          popovertarget="themes"
          popovertargetaction="hide"
        >
          <.icon name={icon} class="size-5" /> {name}
        </button>
      </div>
    </div>
    """
  end

  defp information_modal(assigns) do
    ~H"""
    <dialog
      id="information_modal"
      class="info-dialog max-h-[90dvh] w-[91%] max-w-[640px] rounded-[20px] border-(--line) bg-paper p-[clamp(20px,5vw,36px)] text-ink shadow-[0_20px_70px_#08163238] m-auto overflow-auto overscroll-contain border backdrop:bg-slate-950/65 backdrop:backdrop-blur-sm"
      aria-labelledby="information-title"
      closedby="any"
    >
      <div class="flex items-center justify-between gap-3">
        <h2 id="information-title">{gettext("How it works")}</h2>
        <button
          id="close-information-modal"
          type="button"
          class="icon-action"
          aria-label={gettext("Close")}
          commandfor="information_modal"
          command="close"
        >
          <.icon name="hero-x-mark" class="size-5" />
        </button>
      </div>
      <h3>
        <.icon name="hero-lock-closed" class="size-5" />
        {gettext("Encryption in your browser")}
      </h3>
      <p>
        {gettext(
          "Your secret is never sent to the server in plain text. For each new link, your browser encrypts it with a fresh AES-256-GCM key. The server stores the encrypted text, a verifier and timestamps."
        )}
      </p>
      <h3>
        <.icon name="hero-link" class="size-5" />
        {gettext("The key stays in the link")}
      </h3>
      <p>
        {gettext(
          "Your browser uses HKDF-SHA-256 to derive two keys from the part after #, one for retrieval and one for decryption. It never sends that part to the server. Keep the full link private."
        )}
      </p>
      <h3>
        <.icon name="hero-clock" class="size-5" />
        {gettext("One reveal per link")}
      </h3>
      <p>
        {gettext(
          "Opening the link doesn’t use it up. When you select Reveal, the server deletes the encrypted copy before sending it. If the transfer fails, you can’t retry. Unused links expire automatically."
        )}
      </p>
      <.link
        id="encryption-protocol"
        href="https://github.com/Flo0807/share-a-secret/blob/7c30bcb2191c9e11dd41ad3123ddd6f312efbb5f/docs/client-encryption.md"
        class="text-link inline-flex items-center gap-1.5"
        target="_blank"
        rel="noopener noreferrer"
      >
        {gettext("Read the encryption protocol")}
        <.icon name="hero-arrow-up-right-mini" class="size-4" />
      </.link>
    </dialog>
    """
  end

  attr :home, :boolean, required: true

  defp brand(assigns) do
    ~H"""
    <.link
      href={if @home, do: "#top", else: ~p"/"}
      class="brand inline-flex items-center"
      aria-label={gettext("Share a Secret homepage")}
    >
      <img src={~p"/images/plane.svg"} width="37" height="34" alt="" /> Share a Secret
    </.link>
    """
  end
end
