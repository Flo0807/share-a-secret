#!/usr/bin/env node
import { execFile } from 'node:child_process'
import { randomUUID } from 'node:crypto'
import { createRequire } from 'node:module'
import { promisify } from 'node:util'

const require = createRequire(new URL('../assets/package.json', import.meta.url))
const { chromium } = require('playwright')
const execFileAsync = promisify(execFile)
const timeout = 15_000
const restartTimeout = 120_000
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms))

async function poll(condition, message, limit = timeout) {
  const end = Date.now() + limit
  while (Date.now() < end) {
    try {
      if (await condition()) return
    } catch {}
    await sleep(100)
  }
  throw new Error(message)
}

async function reveal(page, home, link, secret) {
  await page.goto(home, { waitUntil: 'domcontentloaded' })
  await page.goto(link, { waitUntil: 'domcontentloaded' })
  await page.locator('#reveal-secret-root').waitFor({ state: 'visible', timeout })
  await page.waitForFunction(() => !window.location.hash, undefined, { timeout })
  await page.locator('#reveal-secret-button').click({ timeout })
  await page.locator('#secret-output').waitFor({ state: 'visible', timeout })
  if ((await page.locator('#secret-text').inputValue()) !== secret) {
    throw new Error('revealed secret did not match')
  }
}

async function main() {
  const target = new URL(process.argv[2] ?? '')
  const loopback = new Set(['localhost', '127.0.0.1', '::1', '[::1]']).has(target.hostname)
  if (
    target.protocol !== 'https:' || !loopback || target.username || target.password || target.search || target.hash
  ) throw new Error('target must be an HTTPS loopback origin')
  const origin = target.origin
  const home = `${origin}/`
  const readyUrl = `${origin}/readyz`
  const websocketOrigin = origin.replace(/^https:/, 'wss:')
  const secret = `self-hosting browser smoke ${randomUUID()}`
  const sensitive = new Set([secret])
  const outbound = []
  let liveSocket = false
  let wrongSocket = false
  let browser
  const inspect = value => {
    if (value === undefined || value === null) return
    const text = Buffer.isBuffer(value) ? value.toString('utf8') : String(value)
    outbound.push(text)
  }
  const assertPrivate = () => {
    if ([...sensitive].some(item => outbound.some(data => data.includes(item)))) {
      throw new Error('plaintext or fragment root appeared in outbound data')
    }
  }

  try {
    phase = 'opening HTTPS application'
    browser = await chromium.launch({ headless: true })
    const context = await browser.newContext({ ignoreHTTPSErrors: loopback })
    const page = await context.newPage()
    page.on('request', request => [request.url(), request.postData(), JSON.stringify(request.headers())].forEach(inspect))
    page.on('websocket', socket => {
      let sameOrigin = false
      try {
        const url = new URL(socket.url())
        sameOrigin = url.protocol === 'wss:' && url.origin === websocketOrigin
      } catch {}
      if (!sameOrigin) wrongSocket = true
      socket.on('framesent', ({ payload }) => inspect(payload))
      if (sameOrigin) socket.on('framereceived', () => (liveSocket = true))
    })

    const response = await page.goto(home, { waitUntil: 'domcontentloaded' })
    if (!response || response.status() !== 200 || new URL(response.url()).origin !== origin) {
      throw new Error('HTTPS application page did not load')
    }
    const headers = response.headers()
    if (!/max-age=\d+/i.test(headers['strict-transport-security'] ?? '')) throw new Error('HSTS header missing')
    if (!/(^|,)\s*no-store(?:\s*,|$)/i.test(headers['cache-control'] ?? '')) throw new Error('cache header missing')
    if ((headers['referrer-policy'] ?? '').toLowerCase() !== 'no-referrer') throw new Error('referrer header missing')
    const create = page.locator('#create-secret-submit')
    await create.waitFor({ state: 'visible', timeout })
    await poll(() => liveSocket, 'LiveView WebSocket did not connect')
    if (wrongSocket) throw new Error('LiveView WebSocket used the wrong origin')
    const cookie = (await context.cookies(home)).find(item => item.name === '_secret_sharing_key')
    if (!cookie?.secure) throw new Error('session cookie is not secure')

    // Check access logs with a harmless stand-in for an old query-string key.
    const marker = `query-marker-${randomUUID()}`
    const probe = await context.request.get(`${home}?key=${marker}`)
    await probe.dispose()

    phase = 'creating disposable links'
    await page.locator('#secret-input').fill(secret)
    await page.locator('#link-count').fill('2')
    await create.click({ timeout })
    await page.locator('#generated-links-panel').waitFor({ state: 'visible', timeout })
    await page.locator('#link-row-0').waitFor({ state: 'visible', timeout })
    await page.locator('#link-row-1').waitFor({ state: 'visible', timeout })
    const links = [await page.locator('#link-0').inputValue(), await page.locator('#link-1').inputValue()]
    const parsed = links.map(value => {
      const link = new URL(value)
      if (
        link.origin !== origin || link.search ||
        !/^\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(link.pathname) ||
        !/^#v1\.[A-Za-z0-9_-]{43}$/.test(link.hash)
      ) throw new Error('generated link has the wrong origin or shape')
      return link
    })
    if (new Set(links).size !== 2 || new Set(parsed.map(link => link.hash)).size !== 2) {
      throw new Error('generated links were not independent')
    }
    for (const link of parsed) sensitive.add(link.hash.slice(4))
    assertPrivate()

    phase = 'revealing first link'
    await reveal(page, home, links[0], secret)
    assertPrivate()
    phase = 'rejecting reused link'
    await page.goto(home, { waitUntil: 'domcontentloaded' })
    await page.goto(links[0], { waitUntil: 'domcontentloaded' })
    await page.locator('#invalid-link-error').waitFor({ state: 'visible', timeout })
    await page.locator('#reveal-secret-button').waitFor({ state: 'hidden', timeout })

    phase = 'restarting application'
    await execFileAsync('docker', ['compose', 'restart', 'app'], {
      cwd: process.cwd(), timeout: restartTimeout, maxBuffer: 128 * 1024
    })
    phase = 'waiting for application readiness'
    await poll(async () => {
      try {
        const result = await context.request.get(readyUrl, { failOnStatusCode: false, timeout: 5_000 })
        const ok = result.status() === 200
        await result.dispose()
        return ok
      } catch {
        return false
      }
    }, 'application did not become ready after restart', restartTimeout)
    phase = 'revealing second link after restart'
    await reveal(page, home, links[1], secret)
    assertPrivate()
    phase = 'checking application and proxy logs'
    const logs = await execFileAsync('docker', ['compose', 'logs', '--no-color', 'app', 'proxy'])
    if ([marker, ...sensitive].some(item => logs.stdout.includes(item) || logs.stderr.includes(item))) {
      throw new Error('private data appeared in container logs')
    }
    console.log('self-hosting browser smoke passed')
  } finally {
    if (browser) await browser.close().catch(() => {})
  }
}

let phase = 'startup'
main().catch(() => {
  console.error(`self-hosting browser smoke failed during ${phase}`)
  process.exitCode = 1
})
