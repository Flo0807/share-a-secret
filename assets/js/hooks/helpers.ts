export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null
}

export function requireElement<T extends HTMLElement>(
  root: ParentNode,
  selector: string,
  type: new () => T
): T {
  const element = root.querySelector(selector)
  if (!(element instanceof type)) throw new Error(`Missing or invalid hook element ${selector}`)
  return element
}
