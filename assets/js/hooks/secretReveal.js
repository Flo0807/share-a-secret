import {
  clearBytes,
  decryptEncryptedSecret,
  deriveClaimKey,
  parseRootFragment,
  PROTOCOL_VERSION
} from '../secretCrypto.js'
import { takeSecretFragment } from '../secretFragment.js'

export default {
  mounted () {
    this.notice = this.el.querySelector('[data-secret-reveal-target="notice"]')
    this.button = this.el.querySelector('[data-secret-reveal-target="button"]')
    this.loading = this.el.querySelector('[data-secret-reveal-target="loading"]')
    this.error = this.el.querySelector('[data-secret-reveal-target="error"]')
    this.output = this.el.querySelector('[data-secret-reveal-target="output"]')
    this.textarea = this.el.querySelector('[data-secret-reveal-target="textarea"]')
    this.onFragment = () => this.readFragment()
    window.addEventListener('share-secret:fragment', this.onFragment)
    this.onClick = () => this.reveal()
    this.button.addEventListener('click', this.onClick)

    this.readFragment()
  },

  readFragment () {
    const fragment = takeSecretFragment()
    if (!this.output.hidden || !this.loading.hidden) return

    clearBytes(this.root)
    this.root = null
    this.button.disabled = true
    try {
      if (!window.isSecureContext || !window.crypto?.subtle) throw new Error('Web Crypto unavailable')
      this.root = parseRootFragment(fragment)
      this.showNotice()
      this.button.disabled = false
    } catch (_error) {
      this.showError()
    }
  },

  destroyed () {
    window.removeEventListener('share-secret:fragment', this.onFragment)
    this.button.removeEventListener('click', this.onClick)
    clearBytes(this.root)
  },

  async reveal () {
    this.showNotice()
    this.setLoading(true)

    try {
      const id = this.el.dataset.secretId
      const claimKey = await deriveClaimKey(id, this.root)
      const reply = await this.pushEvent('claim-encrypted-secret', { claim_key: claimKey })

      if (!reply.ok || reply.version !== PROTOCOL_VERSION) {
        throw new Error('secret claim failed')
      }

      const secret = await decryptEncryptedSecret(id, reply.payload, this.root)
      this.textarea.value = secret
      this.button.hidden = true
      this.output.hidden = false
      this.notice.hidden = true
      this.textarea.dispatchEvent(new Event('input', { bubbles: true }))
    } catch (_error) {
      this.showError()
    } finally {
      clearBytes(this.root)
      this.root = null
      this.setLoading(false)
    }
  },

  setLoading (loading) {
    this.button.disabled = loading || !this.root
    this.loading.hidden = !loading
  },

  showError () {
    this.notice.hidden = true
    this.error.hidden = false
  },

  showNotice () {
    this.notice.hidden = false
    this.error.hidden = true
  }
}
