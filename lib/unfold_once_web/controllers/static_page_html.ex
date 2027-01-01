defmodule UnfoldOnceWeb.StaticPageHTML do
  use UnfoldOnceWeb, :html

  def show(assigns) do
    ~H"""
    <Layouts.app flash={@flash} page={:static}>
      <div class="w-(--frame) mx-auto">
        <article id="static-page" class={[panel_classes(), "wrap-anywhere"]}>
          <.link id="back-home" href={~p"/"} class={[text_link_classes(), "gap-2"]}>
            <.icon name="hero-arrow-left-mini" class="size-4" /> {gettext("Back to UnfoldOnce")}
          </.link>
          <h1 class="font-[740] tracking-[-0.04em] mt-5 text-3xl">{@static_page.title}</h1>
          <div class={["text-body prose mt-5 max-w-none dark:prose-invert", "prose-h2:text-xl prose-headings:text-ink prose-headings:tracking-tight", "prose-a:text-accent prose-a:underline-offset-4"]}>
            {raw(@static_page.html)}
          </div>
        </article>
      </div>
    </Layouts.app>
    """
  end
end
