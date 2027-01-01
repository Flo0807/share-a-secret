import { ViewHook } from 'phoenix_live_view'

import { isRecord } from './helpers.ts'

const copyEvent = 'share-secret:copy-to-clipboard'

function sourceIdFromEvent(event: Event): string | null {
  if (
    !('detail' in event) ||
    !isRecord(event.detail) ||
    typeof event.detail.sourceId !== 'string'
  ) {
    return null
  }

  return event.detail.sourceId
}

export default class CopyToClipboard extends ViewHook<HTMLButtonElement> {
  private copying = false
  private resetTimer: number | undefined

  private readonly handleCopy = (event: Event): void => {
    if (this.copying) return

    const sourceId = sourceIdFromEvent(event)
    const copySuccess = this.el.dataset.copySuccess
    const copyReset = this.el.dataset.copyReset

    if (!sourceId || copySuccess === undefined || copyReset === undefined || !navigator.clipboard)
      return

    const source = document.getElementById(sourceId)

    if (!(source instanceof HTMLInputElement) && !(source instanceof HTMLTextAreaElement)) return

    this.copying = true

    void this.copy(source.value, copySuccess, copyReset)
  }

  mounted(): void {
    this.copying = false
    this.el.addEventListener(copyEvent, this.handleCopy)
  }

  destroyed(): void {
    this.el.removeEventListener(copyEvent, this.handleCopy)

    if (this.resetTimer !== undefined) {
      window.clearTimeout(this.resetTimer)
      this.resetTimer = undefined
    }
  }

  private async copy(value: string, copySuccess: string, copyReset: string): Promise<void> {
    try {
      await navigator.clipboard.writeText(value)
      this.js().exec(copySuccess)

      this.resetTimer = window.setTimeout(
        () => {
          this.js().exec(copyReset)
          this.copying = false
          this.resetTimer = undefined
        },
        Number.parseInt(this.el.dataset.copyDuration ?? '', 10)
      )
    } catch (error) {
      this.copying = false
      console.error('Unable to copy to clipboard', error)
    }
  }
}
