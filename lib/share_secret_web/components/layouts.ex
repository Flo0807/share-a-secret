defmodule ShareSecretWeb.Layouts do
  use ShareSecretWeb, :html

  embed_templates "layouts/*"

  attr :flash, :map, required: true
  attr :page, :atom, values: [:home, :recipient], required: true
  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header
      id="top"
      class={["z-3 w-(--frame) pt-(--app-top) pb-[22px] relative mx-auto flex items-center justify-between max-[601px]:pb-4", "text-[15px] font-[580]"]}
    >
      <.brand home={@page == :home} />
      <nav class="flex items-center gap-1" aria-label={gettext("Main navigation")}>
        <.link
          id="header-github"
          href="https://github.com/Flo0807/share-a-secret"
          target="_blank"
          rel="noopener noreferrer"
          class={icon_action_classes()}
          aria-label={gettext("GitHub")}
          title={gettext("share-a-secret on GitHub")}
        >
          <.github_icon class="size-5 fill-current" />
        </.link>
        <button
          id="show-information-modal"
          type="button"
          class={icon_action_classes()}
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
        <div class="w-(--frame) mx-auto">
          <section class={panel_classes()}>
            {render_slot(@inner_block)}
            <.link href={~p"/"} class={[text_link_classes(), "mt-7 gap-2"]}>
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
        class={[icon_action_classes(), "md:-mr-[9px]"]}
        aria-label={gettext("Theme")}
        popovertarget="themes"
      >
        <.icon name="hero-sun" class="size-[22px] dark:hidden" />
        <.icon name="hero-moon" class="size-[22px] hidden dark:inline-block" />
      </button>
      <div
        class={["top-[calc(var(--app-top)+48px)] right-[calc((100%-var(--frame))/2)] min-w-[154px] absolute inset-auto m-0", "border-line bg-paper text-ink shadow-[0_10px_24px_#172e5820] rounded-2xl border p-1.5"]}
        id="themes"
        popover="auto"
      >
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
          class={["rounded-[10px] flex w-full items-center gap-2.5 px-3 py-2.5 hover:bg-wash hover:text-accent", "aria-pressed:bg-wash aria-pressed:text-accent forced-colors:aria-pressed:outline-[Highlight] forced-colors:aria-pressed:outline"]}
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
      class="max-h-[90dvh] w-[91%] max-w-[640px] rounded-[20px] border-line bg-paper p-[clamp(20px,5vw,36px)] text-ink shadow-[0_20px_70px_#08163238] m-auto overflow-auto overscroll-contain border backdrop:bg-slate-950/65 backdrop:backdrop-blur-sm"
      aria-labelledby="information-title"
      closedby="any"
    >
      <div class="flex items-center justify-between gap-3">
        <h2 id="information-title" class="text-[24px] font-[720] tracking-[-0.04em]">
          {gettext("How it works")}
        </h2>
        <button
          id="close-information-modal"
          type="button"
          class={[icon_action_classes(:quiet), "-my-[5px] -mr-2"]}
          aria-label={gettext("Close")}
          commandfor="information_modal"
          command="close"
        >
          <.icon name="hero-x-mark" class="size-5" />
        </button>
      </div>
      <.info_section icon="hero-lock-closed" title={gettext("Encryption in your browser")}>
        {gettext(
          "Your secret is never sent to the server in plain text. For each new link, your browser encrypts it with a fresh AES-256-GCM key. The server stores the encrypted text, a verifier and timestamps."
        )}
      </.info_section>
      <.info_section icon="hero-link" title={gettext("The key stays in the link")}>
        {gettext(
          "Your browser uses HKDF-SHA-256 to derive two keys from the part after #, one for retrieval and one for decryption. It never sends that part to the server. Keep the full link private."
        )}
      </.info_section>
      <.info_section icon="hero-clock" title={gettext("One reveal per link")}>
        {gettext(
          "Opening the link doesn’t use it up. When you select Reveal, the server deletes the encrypted copy before sending it. If the transfer fails, you can’t retry. Unused links expire automatically."
        )}
      </.info_section>
      <.link
        id="encryption-protocol"
        href="https://github.com/Flo0807/share-a-secret/blob/7c30bcb2191c9e11dd41ad3123ddd6f312efbb5f/docs/client-encryption.md"
        class={[text_link_classes(), "mt-6 gap-1.5"]}
        target="_blank"
        rel="noopener noreferrer"
      >
        {gettext("Read the encryption protocol")}
        <.icon name="hero-arrow-up-right-mini" class="size-4" />
      </.link>
    </dialog>
    """
  end

  attr :icon, :string, required: true
  attr :title, :string, required: true
  slot :inner_block, required: true

  defp info_section(assigns) do
    ~H"""
    <h3 class="mt-[22px] font-[680] tracking-[-0.015em] mb-1.5 flex items-center gap-2">
      <.icon name={@icon} class="size-5 text-accent shrink-0" />
      {@title}
    </h3>
    <p class="text-[15px] leading-[1.55] text-body">{render_slot(@inner_block)}</p>
    """
  end

  attr :home, :boolean, required: true

  defp brand(assigns) do
    ~H"""
    <.link
      href={if @home, do: "#top", else: ~p"/"}
      class={["brand group gap-[11px] text-[23px] font-[790] tracking-[-0.055em] inline-flex items-center", "max-[366px]:text-[17px] max-[768px]:text-[19px] max-[768px]:gap-2 max-[991px]:text-[21px]"]}
      aria-label={gettext("Share a Secret homepage")}
    >
      <img
        src={~p"/images/plane.svg"}
        width="37"
        height="34"
        alt=""
        class="duration-240 transition-transform max-md:w-[30px] group-hover:-translate-y-[3px] group-hover:translate-x-0.5 group-hover:rotate-6"
      /> Share a Secret
    </.link>
    """
  end
end
