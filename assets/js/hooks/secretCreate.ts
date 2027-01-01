import { ViewHook } from 'phoenix_live_view'
import { buildSecretUrl, createEncryptedSecret, secretTooLarge } from '../secretCrypto.ts'
import { isRecord, requireElement } from './helpers.ts'

function findElements(root: HTMLElement) {
  const error = requireElement(root, '[data-secret-create-target="error"]', HTMLElement)
  const errorText = requireElement(error, 'p', HTMLParagraphElement)
  return {
    form: requireElement(root, '[data-secret-create-target="form"]', HTMLFormElement),
    secretInput: requireElement(root, '[data-secret-create-target="secret"]', HTMLTextAreaElement),
    linkCountInput: requireElement(
      root,
      '[data-secret-create-target="link-count"]',
      HTMLInputElement
    ),
    expirationInput: requireElement(
      root,
      '[data-secret-create-target="expiration"]',
      HTMLSelectElement
    ),
    submitButton: requireElement(root, '[data-secret-create-target="submit"]', HTMLButtonElement),
    decreaseButton: requireElement(root, '#link-decrease', HTMLButtonElement),
    increaseButton: requireElement(root, '#link-increase', HTMLButtonElement),
    visibilityButton: requireElement(root, '#toggle-visibility', HTMLButtonElement),
    loading: requireElement(root, '[data-secret-create-target="loading"]', HTMLElement),
    results: requireElement(root, '[data-secret-create-target="results"]', HTMLElement),
    error,
    errorText,
    defaultError: errorText.textContent
  }
}

export default class SecretCreate extends ViewHook<HTMLDivElement> {
  private readonly elements = findElements(this.el)

  private readonly onSubmit = (event: SubmitEvent): void => {
    event.preventDefault()

    const elements = this.elements
    if (!elements.submitButton.disabled) void this.createLinks()
  }

  private readonly onInput = (): void => {
    this.elements.secretInput.setCustomValidity('')
  }

  private readonly onLinkCountInput = (): void => this.updateLinkCountControls()

  private readonly onDecrease = (): void => this.adjustLinkCount(-1)

  private readonly onIncrease = (): void => this.adjustLinkCount(1)

  private readonly onToggleVisibility = (): void => {
    const { secretInput, visibilityButton } = this.elements
    const nextConcealed = secretInput.dataset.concealed !== 'true'

    secretInput.dataset.concealed = String(nextConcealed)
    visibilityButton.ariaPressed = String(nextConcealed)
  }

  mounted(): void {
    const elements = this.elements
    elements.form.addEventListener('submit', this.onSubmit)
    elements.secretInput.addEventListener('input', this.onInput)
    elements.linkCountInput.addEventListener('input', this.onLinkCountInput)
    elements.decreaseButton.addEventListener('click', this.onDecrease)
    elements.increaseButton.addEventListener('click', this.onIncrease)
    elements.visibilityButton.addEventListener('click', this.onToggleVisibility)
    elements.secretInput.dataset.concealed = 'false'
    elements.visibilityButton.ariaPressed = 'false'
    this.updateLinkCountControls()

    if (
      window.isSecureContext &&
      window.crypto?.subtle &&
      typeof window.crypto.randomUUID === 'function'
    ) {
      for (const control of [
        elements.secretInput,
        elements.linkCountInput,
        elements.expirationInput,
        elements.submitButton
      ]) {
        control.disabled = false
      }
      this.updateLinkCountControls()
      elements.visibilityButton.disabled = false
    } else {
      this.showError(elements.error.dataset.unsupported)
    }
  }

  destroyed(): void {
    const elements = this.elements

    elements.form.removeEventListener('submit', this.onSubmit)
    elements.secretInput.removeEventListener('input', this.onInput)
    elements.linkCountInput.removeEventListener('input', this.onLinkCountInput)
    elements.decreaseButton.removeEventListener('click', this.onDecrease)
    elements.increaseButton.removeEventListener('click', this.onIncrease)
    elements.visibilityButton.removeEventListener('click', this.onToggleVisibility)
  }

  private async createLinks(): Promise<void> {
    const elements = this.elements

    elements.error.hidden = true

    if (secretTooLarge(elements.secretInput.value)) {
      elements.secretInput.setCustomValidity(elements.secretInput.dataset.sizeError ?? '')
    }
    if (!elements.form.reportValidity()) return

    this.setLoading(true)

    try {
      const linkCount = elements.linkCountInput.valueAsNumber
      const expiration = Number(elements.expirationInput.value)
      const encryptedSecrets = await Promise.all(
        Array.from({ length: linkCount }, () => createEncryptedSecret(elements.secretInput.value))
      )

      const reply: unknown = await this.pushEvent('create-encrypted-secrets', {
        expiration,
        entries: encryptedSecrets.map(secret => ({
          id: secret.id,
          payload: secret.payload,
          claim_verifier: secret.claimVerifier
        }))
      })

      if (!isRecord(reply) || reply.ok !== true) {
        const limited = isRecord(reply) && reply.reason === 'rate_limited'
        this.showError(limited ? elements.error.dataset.rateLimited : undefined)
        return
      }

      const links = encryptedSecrets.map((secret, index) => {
        return {
          row: requireElement(this.el, `[data-secret-create-link-row="${index}"]`, HTMLElement),
          input: requireElement(this.el, `[data-secret-create-link="${index}"]`, HTMLInputElement),
          url: buildSecretUrl(window.location.origin, secret.id, secret.root)
        }
      })

      links.forEach(({ row, input, url }) => {
        input.value = url
        row.hidden = false
      })

      elements.secretInput.value = ''
      elements.form.hidden = true
      elements.results.hidden = false
      this.el.querySelector<HTMLElement>('#generated-links-title')?.focus()
    } catch {
      this.showError()
    } finally {
      this.setLoading(false)
    }
  }

  private setLoading(loading: boolean): void {
    const elements = this.elements

    elements.secretInput.readOnly = loading
    elements.form.ariaBusy = String(loading)
    elements.linkCountInput.readOnly = loading
    elements.expirationInput.disabled = loading
    elements.submitButton.disabled = loading
    elements.loading.hidden = !loading
    elements.visibilityButton.disabled = loading
    this.updateLinkCountControls()
  }

  private adjustLinkCount(delta: number): void {
    const input = this.elements.linkCountInput
    const button = delta > 0 ? this.elements.increaseButton : this.elements.decreaseButton
    const focused = document.activeElement === button
    input.stepUp(delta)
    input.dispatchEvent(new Event('input', { bubbles: true }))
    if (focused && button.disabled) input.focus()
  }

  private updateLinkCountControls(): void {
    const { linkCountInput: input, decreaseButton, increaseButton } = this.elements
    const disabled = input.disabled || input.readOnly
    const count = input.valueAsNumber || 1

    decreaseButton.disabled = disabled || count <= Number(input.min)
    increaseButton.disabled = disabled || count >= Number(input.max)
    this.el.dataset.multiple = String(count > 1)
  }

  private showError(message?: string): void {
    const elements = this.elements

    elements.errorText.textContent = message ?? elements.defaultError
    elements.error.hidden = false
    if (elements.form.ariaBusy === 'true') elements.error.focus()
  }
}
