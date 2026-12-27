// Gate for the consumer iPhone bundle (npm run build:ios): fails the build when dist/ could reach
// the network. Looks at what was built, not at what the source intends.
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

const dist = fileURLToPath(new URL('../dist/', import.meta.url))
const files = dir => readdirSync(dir).flatMap(f => { const p = join(dir, f); return statSync(p).isDirectory() ? files(p) : [p] })
// Links a person can choose to open in Safari, and XML namespaces. Nothing here is fetched.
const ALLOWED = [/^https?:\/\/www\.w3\.org\//, /^https:\/\/github\.com\/mohammedsunainali\/barbell/, /^https:\/\/www\.gnu\.org\//, /^https:\/\/(reactjs\.org|react\.dev|reactrouter\.com)\//, /^https?:\/\/localhost/]
const problems = []

const html = readFileSync(join(dist, 'index.html'), 'utf8')
if (!/Content-Security-Policy[^>]*connect-src 'self'/.test(html)) problems.push('index.html has no local-only Content-Security-Policy')

for (const f of files(dist)) {
  if (/\.(jpe?g|gif)$/i.test(f)) problems.push(`${f.slice(dist.length)}: unlicensed exercise media must not ship`)
  if (!/\.(js|html|css|json)$/.test(f)) continue
  const text = readFileSync(f, 'utf8')
  for (const [url] of text.matchAll(/https?:\/\/[a-z0-9][^\s"'`<>\\)}$]*/gi)) {
    if (!ALLOWED.some(a => a.test(url))) problems.push(`${f.slice(dist.length)}: ${url}`)
  }
}
if (problems.length) {
  console.error('Local-only check failed:\n  ' + [...new Set(problems)].join('\n  '))
  process.exit(1)
}
console.log('Local-only check passed: no network origin in the bundle.')
