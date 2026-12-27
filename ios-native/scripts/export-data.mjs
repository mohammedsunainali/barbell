// Exports what the native app shares with the web app: the exercise library, the instructions and
// the body-map outlines. The web source stays the one place these are edited.
//   node ios-native/scripts/export-data.mjs
import { writeFileSync } from 'node:fs'
import { CATALOGUE, smOf } from '../../frontend/src/lib/exercises.js'
import { musclesOf } from '../../frontend/src/lib/muscles.js'
import * as body from '../../frontend/src/lib/body-paths.js'

const out = new URL('../BarbellCore/Sources/BarbellCore/Resources/', import.meta.url)
const sorted = o => Object.fromEntries(Object.entries(o).sort(([a], [b]) => (a < b ? -1 : 1)))

// SVG paths reduced to absolute M, L, C and Z, so Swift needs no arc maths and no shorthand rules.
const TAKES = { m: 2, l: 2, h: 1, v: 1, c: 6, s: 4, q: 4, t: 2, a: 7, z: 0 }
function numbers(body, cmd) {
  if (cmd !== 'a') return (body.match(/[+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?/gi) || []).map(Number)
  const out = []; let i = 0, n = 0
  while (i < body.length) {
    if (/[\s,]/.test(body[i])) { i++; continue }
    if (n % 7 === 3 || n % 7 === 4) { out.push(Number(body[i++])); n++; continue }   // flags may be packed: "01-.19"
    const m = /^[+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?/i.exec(body.slice(i))
    if (!m) throw new Error('bad arc ' + body)
    out.push(Number(m[0])); i += m[0].length; n++
  }
  return out
}
function arc(x1, y1, rx, ry, deg, large, sweep, x2, y2) {
  if (!rx || !ry || (x1 === x2 && y1 === y2)) return [['L', x2, y2]]
  const f = deg * Math.PI / 180, cos = Math.cos(f), sin = Math.sin(f)
  const dx = (x1 - x2) / 2, dy = (y1 - y2) / 2, xp = cos * dx + sin * dy, yp = -sin * dx + cos * dy
  rx = Math.abs(rx); ry = Math.abs(ry)
  const k = xp * xp / (rx * rx) + yp * yp / (ry * ry)
  if (k > 1) { rx *= Math.sqrt(k); ry *= Math.sqrt(k) }
  const den = rx * rx * yp * yp + ry * ry * xp * xp
  const co = (large === sweep ? -1 : 1) * Math.sqrt(Math.max(0, rx * rx * ry * ry - den) / den)
  const cxp = co * rx * yp / ry, cyp = -co * ry * xp / rx
  const cx = cos * cxp - sin * cyp + (x1 + x2) / 2, cy = sin * cxp + cos * cyp + (y1 + y2) / 2
  const a1 = Math.atan2((yp - cyp) / ry, (xp - cxp) / rx)
  let da = Math.atan2((-yp - cyp) / ry, (-xp - cxp) / rx) - a1
  if (sweep && da < 0) da += 2 * Math.PI
  if (!sweep && da > 0) da -= 2 * Math.PI
  const n = Math.ceil(Math.abs(da) / (Math.PI / 2)), step = da / n, h = 4 / 3 * Math.tan(step / 4), out = []
  const at = (c, s) => [cx + rx * c * cos - ry * s * sin, cy + rx * c * sin + ry * s * cos]
  for (let i = 0; i < n; i++) {
    const a = a1 + i * step, b = a + step, ca = Math.cos(a), sa = Math.sin(a), cb = Math.cos(b), sb = Math.sin(b)
    out.push(['C', ...at(ca - h * sa, sa + h * ca), ...at(cb + h * sb, sb - h * cb), ...at(cb, sb)])
  }
  return out
}
function simple(d) {
  const out = []; let x = 0, y = 0, sx = 0, sy = 0, px = 0, py = 0, prev = ''
  for (const [, letter, body] of d.matchAll(/([a-zA-Z])([^a-df-zA-DF-Z]*)/g)) {
    let cmd = letter.toLowerCase(); const rel = letter === cmd, take = TAKES[cmd]
    if (cmd === 'z') { out.push(['Z']); x = sx; y = sy; prev = 'z'; continue }
    const v = numbers(body, cmd)
    if (!v.length || v.length % take) throw new Error('bad path ' + letter + body)
    for (let i = 0; i < v.length; i += take) {
      const a = v.slice(i, i + take), ox = rel ? x : 0, oy = rel ? y : 0
      if (cmd === 'm') { x = ox + a[0]; y = oy + a[1]; if (i === 0) { sx = x; sy = y; out.push(['M', x, y]) } else out.push(['L', x, y]) }
      else if (cmd === 'l') { x = ox + a[0]; y = oy + a[1]; out.push(['L', x, y]) }
      else if (cmd === 'h') { x = ox + a[0]; out.push(['L', x, y]) }
      else if (cmd === 'v') { y = oy + a[0]; out.push(['L', x, y]) }
      else if (cmd === 'a') { const [ex, ey] = [ox + a[5], oy + a[6]]; out.push(...arc(x, y, a[0], a[1], a[2], a[3], a[4], ex, ey)); x = ex; y = ey }
      else if (cmd === 'c' || cmd === 's') {
        const first = cmd === 'c' ? [ox + a[0], oy + a[1]] : 'cs'.includes(prev) && prev ? [2 * x - px, 2 * y - py] : [x, y]
        const r = cmd === 'c' ? a.slice(2) : a
        px = ox + r[0]; py = oy + r[1]; out.push(['C', ...first, px, py, ox + r[2], oy + r[3]]); x = ox + r[2]; y = oy + r[3]
      } else {   // q, t
        const qx = cmd === 'q' ? ox + a[0] : 'qt'.includes(prev) && prev ? 2 * x - px : x, qy = cmd === 'q' ? oy + a[1] : 'qt'.includes(prev) && prev ? 2 * y - py : y
        const [ex, ey] = cmd === 'q' ? [ox + a[2], oy + a[3]] : [ox + a[0], oy + a[1]]
        out.push(['C', x + 2 / 3 * (qx - x), y + 2 / 3 * (qy - y), ex + 2 / 3 * (qx - ex), ey + 2 / 3 * (qy - ey), ex, ey])
        px = qx; py = qy; x = ex; y = ey
      }
      prev = cmd
    }
  }
  return out.map(([c, ...n]) => c + n.map(v => Math.round(v * 10) / 10).join(' ')).join('')
}

const library = CATALOGUE.map(e => ({ id: e.id, n: e.n, bp: e.bp, eq: e.eq, tg: e.tg, sm: smOf(e), m: sorted(musclesOf(e)) }))
const steps = Object.fromEntries(CATALOGUE.map(e => [e.id, e.st || []]))
writeFileSync(new URL('exercises.json', out), JSON.stringify(library))
writeFileSync(new URL('steps.json', out), JSON.stringify(steps))
const views = Object.values(body).find(v => v && v.male)
writeFileSync(new URL('body.json', out), JSON.stringify(Object.fromEntries(Object.entries(views).map(([who, sides]) => [who,
  Object.fromEntries(Object.entries(sides).map(([side, { vb, p }]) => [side, { box: vb.split(' ').map(Number),
    parts: Object.fromEntries(Object.entries(p).map(([k, list]) => [k, list.map(simple)])) }]))]))))
console.log(library.length, 'exercises,', Object.values(steps).filter(s => s.length).length, 'with instructions')

// Names other apps use → our exercise ids, straight from the web importer's own tables.
{
  const { readFileSync, writeFileSync } = await import('node:fs')
  const { HEVY_TITLE_MAP } = await import('../../frontend/src/lib/hevy-id-map.js')
  const src = readFileSync(new URL('../../frontend/src/lib/import-csv.js', import.meta.url), 'utf8')
  const aliases = new Function('return ' + /const ALIAS_EX = (\{[\s\S]*?\n\})/.exec(src)[1])()
  writeFileSync(new URL('../BarbellCore/Sources/BarbellCore/Resources/import-names.json', import.meta.url), JSON.stringify({ aliases, hevy: HEVY_TITLE_MAP }))
  console.log('import names', Object.keys(aliases).length, Object.keys(HEVY_TITLE_MAP).length)
}
