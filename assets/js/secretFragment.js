let capturedFragment = null

export function captureSecretFragment (browser = window) {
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
export function watchSecretFragments () {
  captureSecretFragment()
  const capture = () => {
    if (!window.location.hash) return
    captureSecretFragment()
    window.dispatchEvent(new Event('share-secret:fragment'))
  }
  window.addEventListener('popstate', capture, true)
  window.addEventListener('hashchange', capture)
}

export function takeSecretFragment () {
  const fragment = capturedFragment
  capturedFragment = null
  return fragment
}
