export interface SecretFragmentBrowser {
  readonly location: {
    hash: string
    pathname: string
    search: string
  }
  readonly history: {
    readonly state: unknown
    replaceState: (data: unknown, unused: string, url?: string | URL | null) => void
  }
}

let capturedFragment: string | null = null

export function captureSecretFragment(browser: SecretFragmentBrowser = window): void {
  capturedFragment = browser.location.hash

  if (capturedFragment) {
    browser.history.replaceState(
      browser.history.state,
      '',
      browser.location.pathname + browser.location.search
    )
  }
}

// Opening the complete link again on the same path can be a same-document
// navigation. Scrub it before LiveView processes history navigation, too.
export function watchSecretFragments(): void {
  captureSecretFragment()
  const capture = (): void => {
    if (!window.location.hash) return
    captureSecretFragment()
    window.dispatchEvent(new Event('share-secret:fragment'))
  }
  window.addEventListener('popstate', capture, true)
  window.addEventListener('hashchange', capture)
}

export function takeSecretFragment(): string | null {
  const fragment = capturedFragment
  capturedFragment = null
  return fragment
}
