import { buildSecretUrl, createEncryptedSecret, secretTooLarge } from '../secretCrypto.js'

export default {
  mounted () {
    this.form = this.el.querySelector('[data-secret-create-target="form"]')
    this.secretInput = this.el.querySelector('[data-secret-create-target="secret"]')
    this.linkCountInput = this.el.querySelector('[data-secret-create-target="link-count"]')
    this.expirationInput = this.el.querySelector('[data-secret-create-target="expiration"]')
    this.submitButton = this.el.querySelector('[data-secret-create-target="submit"]')
    this.loading = this.el.querySelector('[data-secret-create-target="loading"]')
    this.error = this.el.querySelector('[data-secret-create-target="error"]')
    this.errorText = this.error.querySelector('p')
    this.defaultError = this.errorText.textContent
    this.results = this.el.querySelector('[data-secret-create-target="results"]')
    this.onSubmit = event => {
      event.preventDefault()
      if (!this.submitButton.disabled) this.createLinks()
    }
    this.onInput = () => this.secretInput.setCustomValidity('')

    this.form.addEventListener('submit', this.onSubmit)
    this.secretInput.addEventListener('input', this.onInput)

    if (window.isSecureContext && window.crypto?.subtle && window.crypto.randomUUID) {
      for (const control of [this.secretInput, this.linkCountInput, this.expirationInput, this.submitButton]) {
        control.disabled = false
      }
    } else {
      this.showError(this.error.dataset.unsupported)
    }
  },

  destroyed () {
    this.form.removeEventListener('submit', this.onSubmit)
    this.secretInput.removeEventListener('input', this.onInput)
  },

  async createLinks () {
    this.hideError()

    if (secretTooLarge(this.secretInput.value)) {
      this.secretInput.setCustomValidity(this.secretInput.dataset.sizeError)
    }
    if (!this.form.reportValidity()) return

    this.setLoading(true)

    try {
      const linkCount = this.linkCountInput.valueAsNumber
      const expiration = Number(this.expirationInput.value)
      const encryptedSecrets = await Promise.all(
        Array.from({ length: linkCount }, () => createEncryptedSecret(this.secretInput.value))
      )

      const reply = await this.pushEvent('create-encrypted-secrets', {
        expiration,
        entries: encryptedSecrets.map(secret => ({
          id: secret.id,
          payload: secret.payload,
          claim_verifier: secret.claimVerifier
        }))
      })

      if (!reply.ok) {
        this.showError(reply.reason === 'rate_limited' ? this.error.dataset.rateLimited : this.defaultError)
        return
      }

      encryptedSecrets.forEach((secret, index) => {
        const row = this.el.querySelector(`[data-secret-create-link-row="${index}"]`)
        const input = this.el.querySelector(`[data-secret-create-link="${index}"]`)
        input.value = buildSecretUrl(window.location.origin, secret.id, secret.root)
        row.hidden = false
      })

      this.secretInput.value = ''
      this.form.hidden = true
      this.results.hidden = false
    } catch (_error) {
      this.showError()
    } finally {
      this.setLoading(false)
    }
  },

  setLoading (loading) {
    this.secretInput.readOnly = loading
    this.linkCountInput.readOnly = loading
    this.expirationInput.disabled = loading
    this.submitButton.disabled = loading
    this.loading.hidden = !loading
  },

  showError (message = this.defaultError) {
    this.errorText.textContent = message
    this.error.hidden = false
  },

  hideError () {
    this.error.hidden = true
  }
}
