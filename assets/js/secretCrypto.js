const encoder = new TextEncoder()
const decoder = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true })

export const PROTOCOL_VERSION = 1
export const ROOT_BYTES = 32
export const IV_BYTES = 12
export const TAG_BYTES = 16
export const MAX_SECRET_BYTES = 64 * 1024
export const MAX_ENVELOPE_BYTES = 1 + IV_BYTES + MAX_SECRET_BYTES + TAG_BYTES

const encryptionInfo = encoder.encode('share-a-secret/v1/encryption')
const claimInfo = encoder.encode('share-a-secret/v1/claim')
const aadPrefix = 'share-a-secret\0v1\0'
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/
const base64UrlPattern = /^[A-Za-z0-9_-]+$/

export function base64UrlEncode (bytes) {
  let binary = ''

  for (let offset = 0; offset < bytes.length; offset += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(offset, offset + 0x8000))
  }

  return btoa(binary)
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replace(/=+$/, '')
}

export function base64UrlDecode (value, expectedLength) {
  if (typeof value !== 'string' || !base64UrlPattern.test(value)) {
    throw new Error('invalid base64url value')
  }

  const paddingLength = (4 - (value.length % 4)) % 4
  const padded = value.replaceAll('-', '+').replaceAll('_', '/') + '='.repeat(paddingLength)

  let binary

  try {
    binary = atob(padded)
  } catch (_error) {
    throw new Error('invalid base64url value')
  }

  const bytes = Uint8Array.from(binary, character => character.charCodeAt(0))

  if (base64UrlEncode(bytes) !== value) {
    throw new Error('non-canonical base64url value')
  }

  if (expectedLength !== undefined && bytes.length !== expectedLength) {
    throw new Error('invalid decoded length')
  }

  return bytes
}

export function validSecretId (id) {
  return typeof id === 'string' && uuidPattern.test(id)
}

export function randomRoot () {
  return crypto.getRandomValues(new Uint8Array(ROOT_BYTES))
}

export function randomIv () {
  return crypto.getRandomValues(new Uint8Array(IV_BYTES))
}

export function parseRootFragment (fragment) {
  // One optional '#', the 'v1.' prefix and an unpadded 32-byte root.
  if (typeof fragment !== 'string' || fragment.length > 4 + Math.ceil(ROOT_BYTES * 8 / 6)) {
    throw new Error('invalid secret fragment')
  }
  const value = fragment.startsWith('#') ? fragment.slice(1) : fragment
  const parts = value.split('.')

  if (parts.length !== 2 || parts[0] !== `v${PROTOCOL_VERSION}`) {
    throw new Error('invalid secret fragment')
  }

  return base64UrlDecode(parts[1], ROOT_BYTES)
}

export function buildSecretUrl (origin, id, root) {
  assertSecretId(id)
  const rootBytes = normalizeRoot(root)
  const url = new URL(`/${id}`, origin)
  url.hash = `v${PROTOCOL_VERSION}.${base64UrlEncode(rootBytes)}`
  rootBytes.fill(0)
  return url.toString()
}

export function secretTooLarge (value) {
  if (value.length > MAX_SECRET_BYTES) return true
  const bytes = encoder.encode(value)
  const tooLarge = bytes.length > MAX_SECRET_BYTES
  bytes.fill(0)
  return tooLarge
}

export async function createEncryptedSecret (secret, options = {}) {
  if (typeof secret !== 'string') {
    throw new Error('secret must be a string')
  }

  const plaintext = encoder.encode(secret)

  if (plaintext.length === 0 || plaintext.length > MAX_SECRET_BYTES) {
    plaintext.fill(0)
    throw new Error('invalid secret length')
  }

  const id = options.id || crypto.randomUUID()
  const root = options.root ? normalizeRoot(options.root) : randomRoot()
  const iv = normalizeIv(options.iv || randomIv())

  assertSecretId(id)

  try {
    const material = await importRoot(root)
    const encryptionKey = await deriveEncryptionKey(material, id)
    const claimKey = await deriveClaimBytes(material, id)
    try {
      const ciphertext = new Uint8Array(await crypto.subtle.encrypt({
        name: 'AES-GCM',
        iv,
        additionalData: additionalData(id),
        tagLength: TAG_BYTES * 8
      }, encryptionKey, plaintext))
      const envelope = concatenate(Uint8Array.of(PROTOCOL_VERSION), iv, ciphertext)
      const claimVerifier = new Uint8Array(await crypto.subtle.digest('SHA-256', claimKey))

      return {
        id,
        payload: base64UrlEncode(envelope),
        claimVerifier: base64UrlEncode(claimVerifier),
        root: base64UrlEncode(root)
      }
    } finally {
      claimKey.fill(0)
    }
  } finally {
    root.fill(0)
    plaintext.fill(0)
  }
}

export async function deriveClaimKey (id, root) {
  assertSecretId(id)
  const rootBytes = normalizeRoot(root)

  try {
    const claimKey = await deriveClaimBytes(await importRoot(rootBytes), id)
    try {
      return base64UrlEncode(claimKey)
    } finally {
      claimKey.fill(0)
    }
  } finally {
    rootBytes.fill(0)
  }
}

export async function decryptEncryptedSecret (id, encodedEnvelope, root) {
  assertSecretId(id)
  const rootBytes = normalizeRoot(root)
  let envelope
  let iv
  let ciphertext

  try {
    envelope = base64UrlDecode(encodedEnvelope)

    if (
      envelope.length <= 1 + IV_BYTES + TAG_BYTES ||
      envelope.length > MAX_ENVELOPE_BYTES ||
      envelope[0] !== PROTOCOL_VERSION
    ) {
      throw new Error('invalid encrypted envelope')
    }

    iv = envelope.slice(1, 1 + IV_BYTES)
    ciphertext = envelope.slice(1 + IV_BYTES)
    const encryptionKey = await deriveEncryptionKey(await importRoot(rootBytes), id)
    const plaintext = new Uint8Array(await crypto.subtle.decrypt({
      name: 'AES-GCM',
      iv,
      additionalData: additionalData(id),
      tagLength: TAG_BYTES * 8
    }, encryptionKey, ciphertext))

    try {
      return decoder.decode(plaintext)
    } finally {
      plaintext.fill(0)
    }
  } finally {
    rootBytes.fill(0)
    clearBytes(envelope)
    clearBytes(iv)
    clearBytes(ciphertext)
  }
}

export function clearBytes (bytes) {
  if (bytes instanceof Uint8Array) bytes.fill(0)
}

function importRoot (root) {
  return crypto.subtle.importKey('raw', root, 'HKDF', false, ['deriveKey', 'deriveBits'])
}

function keyParams (id, info) {
  return { name: 'HKDF', hash: 'SHA-256', salt: encoder.encode(id), info }
}

function deriveEncryptionKey (material, id) {
  return crypto.subtle.deriveKey(keyParams(id, encryptionInfo), material,
    { name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt'])
}

async function deriveClaimBytes (material, id) {
  const bits = await crypto.subtle.deriveBits(keyParams(id, claimInfo), material, ROOT_BYTES * 8)
  return new Uint8Array(bits)
}

function additionalData (id) {
  return encoder.encode(`${aadPrefix}${id}`)
}

function normalizeRoot (root) {
  const bytes = typeof root === 'string' ? base64UrlDecode(root, ROOT_BYTES) : new Uint8Array(root)

  if (bytes.length !== ROOT_BYTES) {
    bytes.fill(0)
    throw new Error('invalid root length')
  }

  return bytes
}

function normalizeIv (iv) {
  const bytes = new Uint8Array(iv)

  if (bytes.length !== IV_BYTES) {
    bytes.fill(0)
    throw new Error('invalid IV length')
  }

  return bytes
}

function assertSecretId (id) {
  if (!validSecretId(id)) throw new Error('invalid secret id')
}

function concatenate (...arrays) {
  const totalLength = arrays.reduce((length, array) => length + array.length, 0)
  const result = new Uint8Array(totalLength)
  let offset = 0

  for (const array of arrays) {
    result.set(array, offset)
    offset += array.length
  }

  return result
}
