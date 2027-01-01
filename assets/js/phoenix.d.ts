// Phoenix provides these modules at build time without declaration files.
declare module 'phoenix_html' {}

declare module 'phoenix-colocated/share_secret' {
  export const hooks: import('phoenix_live_view').HooksOptions
}

interface LiveReloader {
  enableServerLogs(): void
  enableEditorShortcuts(keys: { caller: string; definition: string }): void
}

interface WindowEventMap {
  'phx:live_reload:attached': CustomEvent<LiveReloader>
}

interface Window {
  liveSocket?: import('phoenix_live_view').LiveSocket
  liveReloader?: LiveReloader
}
