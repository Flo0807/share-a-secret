import { ViewHook } from 'phoenix_live_view'
import {
  clearBytes,
  decryptEncryptedSecret,
  deriveClaimKey,
  parseRootFragment,
  PROTOCOL_VERSION
} from '../secretCrypto.ts'
import { takeSecretFragment } from '../secretFragment.ts'
import { isRecord, requireElement } from './helpers.ts'

function findElements(root: HTMLElement) {
  return {
    notice: requireElement(root, '[data-secret-reveal-target="notice"]', HTMLElement),
    button: requireElement(root, '[data-secret-reveal-target="button"]', HTMLButtonElement),
    loading: requireElement(root, '[data-secret-reveal-target="loading"]', HTMLElement),
    error: requireElement(root, '[data-secret-reveal-target="error"]', HTMLElement),
    output: requireElement(root, '[data-secret-reveal-target="output"]', HTMLElement),
    textarea: requireElement(root, '[data-secret-reveal-target="textarea"]', HTMLTextAreaElement)
  }
}

export default class SecretReveal extends ViewHook<HTMLDivElement> {
  private readonly elements = findElements(this.el)
  private root: Uint8Array<ArrayBuffer> | null = null

  private readonly onFragment = (): void => this.readFragment()
  private readonly onClick = (): void => {
    void this.reveal()
  }

  mounted(): void {
    const elements = this.elements
    window.addEventListener('share-secret:fragment', this.onFragment)
    elements.button.addEventListener('click', this.onClick)

    this.readFragment()
  }

  private readFragment(): void {
    const elements = this.elements

    const fragment = takeSecretFragment()
    if (!elements.output.hidden || !elements.loading.hidden) return

    clearBytes(this.root)
    this.root = null
    elements.button.disabled = true
    try {
      if (!window.isSecureContext || !window.crypto?.subtle)
        throw new Error('Web Crypto unavailable')
      this.root = parseRootFragment(fragment)
      this.showNotice()
      elements.button.disabled = false
    } catch {
      this.showError()
    }
  }

  destroyed(): void {
    const elements = this.elements
    window.removeEventListener('share-secret:fragment', this.onFragment)
    elements.button.removeEventListener('click', this.onClick)

    clearBytes(this.root)
    this.root = null
  }

  private async reveal(): Promise<void> {
    const elements = this.elements
    const root = this.root
    if (root === null || elements.button.disabled) return

    this.showNotice()
    this.setLoading(true)

    try {
      const id = this.el.dataset.secretId
      if (id === undefined) throw new Error('missing secret id')

      const claimKey = await deriveClaimKey(id, root)
      const reply: unknown = await this.pushEvent('claim-encrypted-secret', { claim_key: claimKey })

      if (
        !isRecord(reply) ||
        reply.ok !== true ||
        reply.version !== PROTOCOL_VERSION ||
        typeof reply.payload !== 'string'
      ) {
        throw new Error('secret claim failed')
      }

      const secret = await decryptEncryptedSecret(id, reply.payload, root)
      elements.textarea.value = secret
      elements.button.hidden = true
      elements.output.hidden = false
      elements.notice.hidden = true
      elements.textarea.dispatchEvent(new Event('input', { bubbles: true }))
      elements.output.focus()
    } catch {
      this.showError()
      elements.error.focus()
    } finally {
      clearBytes(root)
      if (this.root === root) this.root = null
      this.setLoading(false)
    }
  }

  private setLoading(loading: boolean): void {
    const elements = this.elements

    elements.button.disabled = loading || this.root === null
    elements.button.ariaBusy = String(loading)
    elements.loading.hidden = !loading
  }

  private showError(): void {
    const elements = this.elements

    elements.notice.hidden = true
    elements.error.hidden = false
  }

  private showNotice(): void {
    const elements = this.elements

    elements.notice.hidden = false
    elements.error.hidden = true
  }
}
