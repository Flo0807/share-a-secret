import { ViewHook } from 'phoenix_live_view'
import { requireElement } from './helpers.ts'

export default class CopyToClipboard extends ViewHook<HTMLButtonElement> {
  private copying = false
  private resetTimer: number | undefined
  private readonly status = requireElement(document, `#${this.el.id}-status`, HTMLElement)
  private readonly control = this.el.closest<HTMLElement>('.copy-control')

  private readonly handleCopy = (): void => {
    if (this.copying) return
    const source = document.getElementById(this.el.dataset.copySource ?? '')
    if (!(source instanceof HTMLInputElement) && !(source instanceof HTMLTextAreaElement)) return

    void this.copy(source.value)
  }

  private readonly dismissTooltip = (event: KeyboardEvent): void => {
    if (event.key === 'Escape' && this.control?.matches(':hover, :focus-within')) {
      this.control.dataset.dismissed = 'true'
    }
  }

  private readonly resetTooltip = (): void => {
    if (this.control) delete this.control.dataset.dismissed
  }

  mounted(): void {
    this.el.addEventListener('click', this.handleCopy)
    if (this.control) document.addEventListener('keydown', this.dismissTooltip)
    this.el.addEventListener('blur', this.resetTooltip)
    this.control?.addEventListener('pointerleave', this.resetTooltip)
  }

  destroyed(): void {
    this.el.removeEventListener('click', this.handleCopy)
    document.removeEventListener('keydown', this.dismissTooltip)
    this.el.removeEventListener('blur', this.resetTooltip)
    this.control?.removeEventListener('pointerleave', this.resetTooltip)
    window.clearTimeout(this.resetTimer)
  }

  private async copy(value: string): Promise<void> {
    this.copying = true
    this.status.textContent = ''
    try {
      await navigator.clipboard.writeText(value)
    } catch {
      this.copying = false
      this.status.classList.remove('sr-only')
      this.status.textContent = this.el.dataset.copyError ?? ''
      return
    }

    // Keep keyboard focus on the button while showing the confirmation.
    this.el.ariaDisabled = 'true'
    this.status.classList.add('sr-only')
    this.status.textContent = this.el.dataset.copySuccess ?? ''
    this.resetTimer = window.setTimeout(
      () => {
        this.el.removeAttribute('aria-disabled')
        this.copying = false
      },
      Number.parseInt(this.el.dataset.copyDuration ?? '', 10)
    )
  }
}
