import 'phoenix_html'
import { Socket } from 'phoenix'
import { LiveSocket } from 'phoenix_live_view'
import { hooks as colocatedHooks } from 'phoenix-colocated/share_secret'
import topbar from 'topbar'
import { themeChange } from 'theme-change'
import * as Hooks from './hooks/index.ts'
import { watchSecretFragments } from './secretFragment.ts'

// LiveView includes window.location.href in its join payload. Scrub even
// malformed fragments before LiveSocket can capture the URL.
watchSecretFragments()
themeChange(false)

const csrfToken = document.querySelector<HTMLMetaElement>('meta[name="csrf-token"]')?.content
if (!csrfToken) throw new Error('Missing CSRF token')

const liveSocket = new LiveSocket('/live', Socket, {
  params: { _csrf_token: csrfToken },
  hooks: { ...Hooks, ...colocatedHooks }
})

topbar.config({ barColors: { 0: '#29d' }, shadowColor: 'rgba(0, 0, 0, .3)' })
window.addEventListener('phx:page-loading-start', () => topbar.show(300))
window.addEventListener('phx:page-loading-stop', () => {
  topbar.hide()
  themeChange(false)
})

function updateAppHeight() {
  document.documentElement.style.setProperty('--app-height', `${window.innerHeight}px`)
}

window.addEventListener('resize', updateAppHeight)
updateAppHeight()
liveSocket.connect()

if (process.env.NODE_ENV === 'development') {
  window.liveSocket = liveSocket
  window.addEventListener('phx:live_reload:attached', ({ detail: reloader }) => {
    reloader.enableServerLogs()
    reloader.enableEditorShortcuts({ caller: 'c', definition: 'd' })
    window.liveReloader = reloader
  })
}
