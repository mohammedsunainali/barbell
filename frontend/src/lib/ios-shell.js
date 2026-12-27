// What the iPhone app needs from iOS itself and a WebView cannot give it: haptics (WebKit has no
// navigator.vibrate), a status bar and keyboard in the app's own theme rather than the phone's,
// and an alert when a rest runs out behind a locked screen, where this page's timers are frozen.
//
// Every function is a no-op off the iOS app. The native half is ios/App/App/ShellPlugin.swift.
import { MOBILE } from './mobile.js'
import { t } from './i18n-core.js'

// Capacitor's bridge puts itself on the window before any script of ours runs, so this is safe to
// ask synchronously from the first render on.
export const isIOS = () => MOBILE && globalThis.Capacitor?.getPlatform?.() === 'ios'

// registerPlugin() hands back a Proxy that answers every property, `then` included — returned bare
// from an async function it would be awaited forever. Hence the call goes through here.
let shell = null
const call = async (method, args) => {
  if (!isIOS()) return
  try {
    if (!shell) { const { registerPlugin } = await import('@capacitor/core'); shell = { plugin: registerPlugin('Shell') } }
    await shell.plugin[method](args)
  } catch (e) { /* cosmetic, never worth an error */ }
}

// The same argument navigator.vibrate takes. A pattern means "the timer is over", a single pulse
// "that tap counted" — iOS has a feel for each and no way to play a duration.
export const hapticKind = p => (Array.isArray(p) ? 'success' : 'light')
export const haptic = p => call('haptic', { kind: hapticKind(p) })

// theme: 'dark' | 'light' | 'system'. System hands the choice back to iOS, which is also what
// makes prefers-color-scheme in the page report the phone's setting again.
export const setAppearance = theme => call('setAppearance', { theme: theme === 'light' || theme === 'system' ? theme : 'dark' })

// The first real frame is on screen: the native launch screen, still covering the page, can go.
export const shellReady = () => call('ready')

/* ---------- rest over, phone locked ---------- */
export const REST_ALERT_ID = 900   // clear of the reminder ids in mobile.js (100–106, 1000+)

// `silent` is iOS-only and means "not while the app is on screen": there the page itself beeps.
// A sound name iOS does not find plays the system default, which is the sound wanted.
export const restNotification = (endsAt, sound) => ({
  id: REST_ALERT_ID,
  title: t('Rest over — next set!'),
  body: '',
  silent: true,
  ...(sound ? { sound: 'default' } : {}),
  schedule: { at: new Date(endsAt) },
})

// One at a time and in order: a +15 s tap right after a set is ticked must not have its cancel
// overtaken by the schedule it replaces.
let queue = Promise.resolve()
const inOrder = fn => {
  if (!isIOS()) return Promise.resolve(false)
  queue = queue.then(fn).catch(() => false)
  return queue
}
const plugin = async () => ({ LN: (await import('@capacitor/local-notifications')).LocalNotifications })
const cancel = LN => LN.cancel({ notifications: [{ id: REST_ALERT_ID }] })

// Asks for the permission the first time a rest starts — the moment it explains itself. iOS asks
// once and remembers; a "no" is final until the user changes it in the system settings.
const allowed = async LN => {
  let p = await LN.checkPermissions()
  if (p.display === 'prompt' || p.display === 'prompt-with-rationale') p = await LN.requestPermissions()
  return p.display === 'granted'
}

export const allowRestAlert = () => inOrder(async () => { const { LN } = await plugin(); return allowed(LN) })
export const scheduleRestAlert = (endsAt, sound) => inOrder(async () => {
  const { LN } = await plugin()
  await cancel(LN)
  // The permission sheet can outlast a short rest; an alert for a moment already gone fires at once.
  if (!(await allowed(LN)) || endsAt <= Date.now()) return false
  await LN.schedule({ notifications: [restNotification(endsAt, sound)] })
  return true
})
export const cancelRestAlert = () => inOrder(async () => { const { LN } = await plugin(); await cancel(LN); return true })
