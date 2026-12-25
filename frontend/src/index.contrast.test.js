import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import { ACCENTS } from './lib/format.js'

// The accent as text on the light theme. The brand yellow on white is 1.21:1, which is how links
// and ghost buttons came to be invisible there. Read from the stylesheet itself, so a new accent
// or a changed surface is held to the same bar.
const css = readFileSync(new URL('./index.css', import.meta.url), 'utf8')
const tokens = readFileSync(new URL('./brand/tokens.css', import.meta.url), 'utf8')

const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16))
const lum = c => {
  const [r, g, b] = c.map(v => v / 255).map(v => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4))
  return 0.2126 * r + 0.7152 * g + 0.0722 * b
}
const contrast = (a, b) => {
  const [hi, lo] = [lum(a), lum(b)].sort((x, y) => y - x)
  return (hi + 0.05) / (lo + 0.05)
}
const over = (top, base, alpha) => top.map((v, i) => v * alpha + base[i] * (1 - alpha))

const light = css.match(/:root\[data-theme="light"\] \{([\s\S]*?)\n\}/)[1]
const inLight = name => light.match(new RegExp('--' + name + ':\\s*(#[0-9a-fA-F]{6})'))[1]
const surfaces = ['surface', 'bg', 'surface-2'].map(n => rgb(inLight(n)))
const fill = accent => {
  const v = css.match(new RegExp(':root\\[data-accent="' + accent + '"\\]\\s*\\{ --acc:var\\(--([\\w-]+)\\)'))[1]
  return rgb(v === 'bb-yellow' ? tokens.match(/--bb-yellow:(#\w{6})/)[1] : inLight(v))
}
const text = accent => rgb(css.match(new RegExp('\\[data-theme="light"\\]\\[data-accent="' + accent + '"\\]\\s*\\{ --acc-text:(#\\w{6})'))[1])

describe('light theme text colours', () => {
  it.each(Object.keys(ACCENTS))('%s is readable on every surface, tinted or not', accent => {
    for (const s of surfaces) {
      expect(contrast(text(accent), s)).toBeGreaterThanOrEqual(4.5)
      expect(contrast(text(accent), over(fill(accent), s, 0.16))).toBeGreaterThanOrEqual(4.5)
    }
  })

  it('the status yellow is readable too', () => {
    const y = rgb(inLight('yellow')), t = rgb(inLight('yellow-text'))
    for (const s of surfaces) {
      expect(contrast(t, s)).toBeGreaterThanOrEqual(4.5)
      expect(contrast(t, over(y, s, 0.18))).toBeGreaterThanOrEqual(4.5)
    }
  })

  it('no stylesheet paints text with the raw accent or yellow', () => {
    for (const f of ['index.css', 'coach.css', 'admin.css']) {
      const src = readFileSync(new URL('./' + f, import.meta.url), 'utf8')
      expect(src.match(/(?<![-\w])color:\s*var\(--(acc|yellow)\)/g), f).toBe(null)
    }
  })
})
