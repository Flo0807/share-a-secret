import { ViewHook } from 'phoenix_live_view'

export default class DynamicTextArea extends ViewHook<HTMLTextAreaElement> {
  private readonly onResize = (): void => this.resize()

  mounted(): void {
    this.resize()

    this.el.addEventListener('input', this.onResize)
    this.el.addEventListener('change', this.onResize)
  }

  updated(): void {
    this.resize()
  }

  destroyed(): void {
    this.el.removeEventListener('input', this.onResize)
    this.el.removeEventListener('change', this.onResize)
  }

  resize(): void {
    this.el.style.height = '0'

    // Add 2px to prevent scrollbar
    const contentHeight = this.el.scrollHeight + 2

    const minHeight = Number.parseInt(this.el.dataset.minHeight ?? '40', 10)
    const finalHeight = Math.max(contentHeight, minHeight)

    this.el.style.height = `${finalHeight}px`
  }
}
