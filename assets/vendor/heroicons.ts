import { readdirSync, readFileSync } from 'node:fs'
import { basename, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import plugin from 'tailwindcss/plugin'

const variants = [
  ['', '24/outline', 6],
  ['-solid', '24/solid', 6],
  ['-mini', '20/solid', 5],
  ['-micro', '16/solid', 4]
] as const

export default plugin(({ matchComponents }) => {
  const iconsDir = fileURLToPath(new URL('../../deps/heroicons/optimized/', import.meta.url))
  const icons = new Map<string, { path: string; size: number }>()
  for (const [suffix, dir, size] of variants) {
    for (const file of readdirSync(join(iconsDir, dir))) {
      const name = basename(file, '.svg') + suffix
      icons.set(name, { path: join(iconsDir, dir, file), size })
    }
  }

  matchComponents(
    {
      hero: (name): Record<string, string> => {
        const icon = icons.get(name)
        if (!icon) return {}
        const svg = readFileSync(icon.path, 'utf8').replace(/[\r\n]/g, '')
        const size = `calc(var(--spacing) * ${icon.size})`
        return {
          [`--hero-${name}`]: `url('data:image/svg+xml;utf8,${encodeURIComponent(svg)}')`,
          '-webkit-mask': `var(--hero-${name})`,
          mask: `var(--hero-${name})`,
          'mask-repeat': 'no-repeat',
          'background-color': 'currentColor',
          'vertical-align': 'middle',
          display: 'inline-block',
          width: size,
          height: size
        }
      }
    },
    { values: Object.fromEntries(Array.from(icons.keys(), name => [name, name])) }
  )
})
