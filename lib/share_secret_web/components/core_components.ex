defmodule ShareSecretWeb.CoreComponents do
  @moduledoc """
  Provides core UI components.
  """
  use Gettext, backend: ShareSecret.Gettext
  use Phoenix.Component
  use ShareSecretWeb, :verified_routes

  alias Phoenix.LiveView.JS

  def panel_classes do
    "w-full min-w-0 scroll-mt-18 rounded-[20px] border border-line/75 bg-paper p-[clamp(20px,5vw,32px)] shadow-panel max-[601px]:rounded-2xl"
  end

  def icon_action_classes(tone \\ :default) do
    [
      "grid size-10 place-items-center rounded-full transition-colors duration-180 not-disabled:hover:bg-wash",
      if(tone == :quiet, do: "text-quiet", else: "not-disabled:hover:text-accent")
    ]
  end

  def title_classes(page) do
    [
      "text-[21px] font-[720] tracking-[-0.035em]",
      case page do
        :home -> "max-[768px]:text-[19px] max-[366px]:text-[17px]"
        :recipient -> "leading-[1.2]"
      end
    ]
  end

  def text_link_classes do
    "inline-flex items-center text-[15px] font-[630] text-accent underline-offset-4 transition-colors duration-180 hover:underline"
  end

  @doc "Shared Tailwind styles for primary buttons."
  def action_classes(variant) do
    [
      "inline-flex items-center justify-center gap-2.5 rounded-xl border border-[#2855df] bg-[#315fee]",
      "text-base font-[650] tracking-[-0.01em] text-white shadow-action select-none",
      "transition-[background-color,box-shadow,translate] duration-200 not-disabled:hover:-translate-y-px not-disabled:hover:bg-[#214fdb] not-disabled:hover:shadow-action-hover",
      case variant do
        :submit ->
          "min-h-[50px] w-full px-5 enabled:active:translate-y-px disabled:opacity-[.68] md:min-h-[54px]"

        :regular ->
          "min-h-[54px] px-5 align-middle text-shadow-[0_0.5px_#ffffff26]"

        :compact ->
          "min-h-[46px] px-3 align-middle"
      end
    ]
  end

  @doc "Common field borders and focus treatment, including the composite link counter."
  def field_classes(kind) do
    [
      "w-full min-w-0 rounded-xl border border-field-border text-base text-ink transition-[box-shadow,border-color]",
      "field-focus:border-accent field-focus:shadow-field-focus field-focus:outline-2 field-focus:outline-offset-1 field-focus:outline-accent",
      kind != :stepper && "block",
      case kind do
        :stepper ->
          "grid h-12 grid-cols-[44px_minmax(0,1fr)_44px] items-center bg-paper max-[991px]:grid-cols-[36px_minmax(0,1fr)_36px] max-[366px]:grid-cols-[32px_minmax(0,1fr)_32px]"

        :select ->
          "h-12 bg-paper px-3"

        kind when kind in [:textarea, :output] ->
          [
            "mt-[15px] min-h-36 max-h-[230px] resize-y appearance-none bg-field px-4 py-[15px] align-middle leading-[1.55]",
            if(kind == :output,
              do: "shadow-inset-field",
              else:
                "placeholder:text-quiet placeholder:opacity-95 max-md:mt-[13px] max-md:min-h-28 max-md:p-[13px]"
            )
          ]

        :input ->
          "h-[46px] appearance-none bg-field px-3 align-middle read-only:shadow-inset-field"
      end
    ]
  end

  attr :id, :string, required: true
  attr :large, :boolean, default: false
  attr :rest, :global

  def spinner(assigns) do
    ~H"""
    <span
      id={@id}
      class={["shrink-0 rounded-full motion-safe:[animation-duration:800ms] motion-safe:animate-spin", spinner_size(@large)]}
      aria-hidden="true"
      hidden
      {@rest}
    ></span>
    """
  end

  defp spinner_size(true), do: "size-6 border-[3px] border-white border-r-transparent"
  defp spinner_size(false), do: "size-[17px] border-2 border-white/50 border-t-white"

  @doc """
  Renders an input with label.

  A `Phoenix.HTML.FormField` may be passed as argument,
  which is used to retrieve the input name, id, and values.
  Otherwise all attributes may be passed explicitly.

  ## Types

  This function accepts all HTML input types, considering that:

    * You may also set `type="select"` to render a `<select>` tag

    * `type="checkbox"` is used exclusively to render boolean values

    * For live file uploads, see `Phoenix.Component.live_file_input/1`

  See https://developer.mozilla.org/en-US/docs/Web/HTML/Element/input
  for more information.

  ## Examples

      <.input field={@form[:email]} type="email" />
  """
  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any

  attr :class, :any, default: nil, doc: "the input classes to use over defaults"
  attr :error_class, :string, default: nil, doc: "the input error class to use over defaults"

  attr :type, :string,
    default: "text",
    values: ~w(checkbox color date datetime-local email file hidden month number password
               range radio search select tel text textarea time url week)

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :errors, :list, default: []
  attr :checked, :boolean, doc: "the checked flag for checkbox inputs"
  attr :prompt, :string, default: nil, doc: "the prompt for select inputs"
  attr :options, :list, doc: "the options to pass to Phoenix.HTML.Form.options_for_select/2"
  attr :multiple, :boolean, default: false, doc: "the multiple flag for select inputs"

  attr :rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list max maxlength min minlength
                multiple pattern placeholder readonly required rows size step)

  slot :inner_block

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    errors = if Phoenix.Component.used_input?(field), do: field.errors, else: []

    assigns
    |> assign(field: nil, id: assigns.id || field.id)
    |> assign(:errors, Enum.map(errors, &translate_error(&1)))
    |> assign_new(:name, fn -> if assigns.multiple, do: field.name <> "[]", else: field.name end)
    |> assign_new(:value, fn -> field.value end)
    |> input()
  end

  def input(%{type: "checkbox"} = assigns) do
    assigns =
      assign_new(assigns, :checked, fn ->
        Phoenix.HTML.Form.normalize_value("checkbox", assigns[:value])
      end)

    ~H"""
    <div class="min-w-0">
      <label class="block min-w-0">
        <input type="hidden" name={@name} value="false" disabled={@rest[:disabled]} />
        <span class="text-ink inline-flex items-center gap-2 text-sm">
          <input
            type="checkbox"
            id={@id}
            name={@name}
            value="true"
            checked={@checked}
            class={@class || "size-5 accent-accent rounded"}
            {@rest}
          />{@label}
        </span>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "select"} = assigns) do
    ~H"""
    <div class="min-w-0">
      <label class="block min-w-0">
        <span :if={@label} class="text-ink mb-2 block text-sm font-semibold">{@label}</span>
        <select
          id={@id}
          name={@name}
          class={[@class || field_classes(:select), @errors != [] && (@error_class || "border-invalid!")]}
          multiple={@multiple}
          {@rest}
        >
          <option :if={@prompt} value="">{@prompt}</option>
          {Phoenix.HTML.Form.options_for_select(@options, @value)}
        </select>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "textarea"} = assigns) do
    ~H"""
    <div class="min-w-0">
      <label class="block min-w-0">
        <span :if={@label} class="text-ink mb-2 block text-sm font-semibold">{@label}</span>
        <textarea
          id={@id}
          phx-hook="DynamicTextArea"
          name={@name}
          class={[@class || field_classes(:textarea), @errors != [] && (@error_class || "border-invalid!")]}
          data-min-height={100}
          {@rest}
        >{Phoenix.HTML.Form.normalize_value("textarea", @value)}</textarea>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  # All other inputs text, datetime-local, url, password, etc. are handled here...
  def input(assigns) do
    ~H"""
    <div class="min-w-0">
      <label class="block min-w-0">
        <span :if={@label} class="text-ink mb-2 block text-sm font-semibold">{@label}</span>
        <input
          type={@type}
          name={@name}
          id={@id}
          value={Phoenix.HTML.Form.normalize_value(@type, @value)}
          class={[@class || field_classes(:input), @errors != [] && (@error_class || "border-invalid!")]}
          {@rest}
        />
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  @doc """
  Generates a generic error message.
  """
  slot :inner_block, required: true

  def error(assigns) do
    ~H"""
    <p class="text-invalid mt-1.5 flex items-center gap-2 text-sm">
      <.icon name="hero-exclamation-circle-solid" class="size-5" />
      {render_slot(@inner_block)}
    </p>
    """
  end

  @doc """
  Renders a secret link with a copy button.
  """
  attr :id, :string, required: true, doc: "unique id for the link"
  attr :number, :integer, required: true
  attr :class, :string, default: nil, doc: "extra class to be added to the link"
  attr :rest, :global, doc: "additional attributes for the link input"

  def secret_link(assigns) do
    ~H"""
    <div class={["grid-cols-[minmax(0,1fr)_auto] grid gap-x-2", @class]}>
      <input
        id={@id}
        type="text"
        class={field_classes(:input)}
        aria-label={gettext("Secret link %{number}", number: @number)}
        autocomplete="off"
        spellcheck="false"
        readonly
        {@rest}
      />

      <.copy_to_clipboard
        id={"copy-#{@id}"}
        compact
        tooltip={gettext("Copy")}
        aria-label={gettext("Copy link %{number}", number: @number)}
        clipboard_element_id={@id}
      >
        <:active>
          <.icon name="hero-clipboard-document-check" />
        </:active>
        <:idle>
          <.icon name="hero-clipboard" />
        </:idle>
      </.copy_to_clipboard>
    </div>
    """
  end

  @doc """
  Renders an alert.
  """
  attr :type, :atom, required: true, values: [:error, :info, :warning], doc: "alert type"
  attr :text, :string, required: true, doc: "text to be displayed in the alert"
  attr :prominent, :boolean, default: false
  attr :class, :string, default: nil, doc: "extra class to be added to the alert"
  attr :rest, :global

  def alert(assigns) do
    ~H"""
    <div
      class={["grid-cols-[auto_1fr] shadow-message grid items-center gap-4 rounded-lg px-4 py-3 text-sm", message_classes(@type, @prominent), @class]}
      {@rest}
    >
      <.icon name={
        if @type == :info, do: "hero-information-circle", else: "hero-exclamation-triangle"
      } />
      <p>{@text}</p>
    </div>
    """
  end

  defp message_classes(:error, prominent) do
    [
      "[--message-edge:oklch(56.8%_0.1552_13.428/0.2)]",
      if(prominent,
        do: "border border-danger-surface bg-danger-surface text-on-danger",
        else: "bg-[#ffe6e6] text-[#892326] leading-[1.6]"
      )
    ]
  end

  defp message_classes(:info, _),
    do: "leading-[1.6] bg-wash text-body [--message-edge:oklch(59.2%_0.128_232.661/0.2)]"

  defp message_classes(:warning, _), do: "bg-amber-100 text-amber-950 [--message-edge:#d9770633]"

  @doc """
  Renders a [Heroicon](https://heroicons.com).

  Heroicons come in three styles – outline, solid, and mini.
  By default, the outline style is used, but solid and mini may
  be applied by using the `-solid` and `-mini` suffix.

  You can customize the size and colors of the icons by setting
  width, height, and background color classes.

  Icons are extracted from `deps/heroicons/optimized` and bundled
  within your compiled app.css by the plugin in `assets/vendor/heroicons.ts`.

  ## Examples

      <.icon name="hero-x-mark-solid" />
      <.icon name="hero-arrow-path" class="ml-1 w-3 h-3 animate-spin" />
  """
  attr :name, :string, required: true
  attr :class, :string, default: nil

  def icon(%{name: "hero-" <> _} = assigns) do
    ~H"""
    <span class={[@name, "forced-colors:forced-color-adjust-none forced-colors:bg-[CanvasText] forced-colors:in-[button:disabled]:bg-[GrayText]", @class]} />
    """
  end

  @doc """
  Renders the github icon.
  """
  attr :class, :string, default: nil, doc: "extra class to be added to the icon"

  def github_icon(assigns) do
    ~H"""
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" class={@class}>
      <path d="M256,32C132.3,32,32,134.9,32,261.7c0,101.5,64.2,187.5,153.2,217.9a17.56,17.56,0,0,0,3.8.4c8.3,0,11.5-6.1,11.5-11.4,0-5.5-.2-19.9-.3-39.1a102.4,102.4,0,0,1-22.6,2.7c-43.1,0-52.9-33.5-52.9-33.5-10.2-26.5-24.9-33.6-24.9-33.6-19.5-13.7-.1-14.1,1.4-14.1h.1c22.5,2,34.3,23.8,34.3,23.8,11.2,19.6,26.2,25.1,39.6,25.1a63,63,0,0,0,25.6-6c2-14.8,7.8-24.9,14.2-30.7-49.7-5.8-102-25.5-102-113.5,0-25.1,8.7-45.6,23-61.6-2.3-5.8-10-29.2,2.2-60.8a18.64,18.64,0,0,1,5-.5c8.1,0,26.4,3.1,56.6,24.1a208.21,208.21,0,0,1,112.2,0c30.2-21,48.5-24.1,56.6-24.1a18.64,18.64,0,0,1,5,.5c12.2,31.6,4.5,55,2.2,60.8,14.3,16.1,23,36.6,23,61.6,0,88.2-52.4,107.6-102.3,113.3,8,7.1,15.2,21.1,15.2,42.5,0,30.7-.3,55.5-.3,63,0,5.4,3.1,11.5,11.4,11.5a19.35,19.35,0,0,0,4-.4C415.9,449.2,480,363.1,480,261.7,480,134.9,379.7,32,256,32Z">
      </path>
    </svg>
    """
  end

  attr :id, :string, required: true, doc: "the unique id of the copy button"

  attr :clipboard_element_id, :string,
    required: true,
    doc: "the element id of the clipboard element"

  attr :tooltip, :string, default: nil
  attr :compact, :boolean, default: false

  attr :animation_duration, :integer,
    default: 1000,
    doc: "the duration of the animation in milliseconds"

  attr :class, :string, default: nil, doc: "extra class to be added to the button"

  attr :rest, :global

  slot :active, doc: "the inner block that renders the button content when it is active"
  slot :idle, doc: "the inner block that renders the button content when it is in idle"

  def copy_to_clipboard(assigns) do
    ~H"""
    <div class={@tooltip && "copy-control relative"}>
      <button
        id={@id}
        type="button"
        phx-hook="CopyToClipboard"
        data-copy-source={@clipboard_element_id}
        data-copy-success={gettext("Copied to clipboard.")}
        data-copy-error={gettext("Copy failed. Select the text and copy it manually.")}
        data-copy-duration={@animation_duration}
        class={["group/copy", action_classes(if @compact, do: :compact, else: :regular), @class]}
        {@rest}
      >
        <span id={"#{@id}-idle"} class="group-aria-disabled/copy:hidden">
          {render_slot(@idle)}
        </span>
        <span id={"#{@id}-active"} class="hidden group-aria-disabled/copy:inline">
          {render_slot(@active)}
        </span>
      </button>
      <span
        :if={@tooltip}
        aria-hidden="true"
        class={copy_tooltip_classes()}
      >
        {@tooltip}
      </span>
    </div>
    <span
      id={"#{@id}-status"}
      class="text-[14px] text-body sr-only col-span-full block not-[.sr-only]:not-empty:mt-2"
      role="status"
      aria-atomic="true"
    ></span>
    """
  end

  defp copy_tooltip_classes do
    [
      "copy-tooltip pointer-events-none absolute bottom-[calc(100%+9px)] left-1/2 z-4 -translate-x-1/2",
      "rounded-[7px] bg-ink px-2.5 py-[5px] text-[13px] leading-[1.4] font-semibold whitespace-nowrap text-paper",
      "opacity-0 transition-opacity tooltip-visible:pointer-events-auto tooltip-visible:opacity-100",
      # Bridge the gap so the tooltip stays open when the pointer moves onto it.
      "before:absolute before:inset-x-0 before:top-full before:-bottom-2.5",
      "after:absolute after:top-full after:left-1/2 after:-translate-x-1/2 after:-translate-y-px",
      "after:border-5 after:border-transparent after:border-t-ink forced-colors:border forced-colors:border-[CanvasText]"
    ]
  end

  ## JS Commands

  def show(js \\ %JS{}, selector) do
    JS.show(js,
      to: selector,
      transition:
        {"transition-all transform ease-out duration-300",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95",
         "opacity-100 translate-y-0 sm:scale-100"}
    )
  end

  def hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition:
        {"transition-all transform ease-in duration-200",
         "opacity-100 translate-y-0 sm:scale-100",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95"}
    )
  end

  def translate_error({msg, opts}) do
    # When using gettext, we typically pass the strings we want
    # to translate as a static argument:
    #
    #     # Translate the number of files with plural rules
    #     dngettext("errors", "1 file", "%{count} files", count)
    #
    # However the error messages in our forms and APIs are generated
    # dynamically, so we need to translate them by calling Gettext
    # with our gettext backend as first argument. Translations are
    # available in the errors.po file (as we use the "errors" domain).
    if count = opts[:count] do
      Gettext.dngettext(ShareSecret.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(ShareSecret.Gettext, "errors", msg, opts)
    end
  end
end
