// @vitest-environment happy-dom
// The consumer iPhone build must start, upgrade and run without an account or a request.
import { beforeEach, describe, expect, it, vi } from 'vitest'

const files = vi.hoisted(() => ({}))
vi.mock('./product.js', () => ({ LOCAL_ONLY: true }))
vi.mock('./mobile.js', async original => ({
  ...(await original()), MOBILE: true, initReminderSync() {}, onAppActive() {}, syncReminder: async () => true,
  nativeLoad: async () => files.state || null,
  nativeSave: async s => { files.state = structuredClone(s) },
  loadRemoteFile: async () => files.remote || null,
  saveRemoteFile: async r => { files.remote = r },
  readJsonFile: async () => null, writeJsonFile: async () => {}
}))

const start = async () => {
  vi.resetModules()
  const { useStore } = await import('../store/useStore.js')
  await useStore.getState().boot()
  return useStore
}
const workout = { id: 'w1', d: '2026-12-01', entries: [] }

beforeEach(() => {
  localStorage.clear()
  delete files.state; delete files.remote
  globalThis.fetch = vi.fn(() => { throw new Error('network used') })
})

describe('local-only start', () => {
  it('a new install goes to onboarding without a request', async () => {
    const store = await start()
    expect(store.getState()).toMatchObject({ ready: true, needsMobileOnboarding: true, user: null })
    expect(fetch).not.toHaveBeenCalled()
  })
  it('an install with data and no onboarding goes straight in', async () => {
    files.state = { _ts: 5, workouts: [workout], routines: [], bodyweight: [] }
    const store = await start()
    expect(store.getState().needsMobileOnboarding).toBe(false)
    expect(store.getState().S.workouts).toHaveLength(1)
  })
  it('an unfinished onboarding is offered again, even once the plan is saved', async () => {
    files.state = { _ts: 5, workouts: [], routines: [{ id: 'g', ex: [] }], bodyweight: [], onboarding: { version: 4, step: 'plan', startedAt: 1, complete: false } }
    expect((await start()).getState().needsMobileOnboarding).toBe(true)
  })
})

describe('a phone that was paired to a server before the update', () => {
  beforeEach(() => {
    files.remote = { mode: 'remote', base: 'https://gym.example', token: 'secret', user: { id: 'u1', name: 'Sam' } }
    localStorage.setItem('gym_user', JSON.stringify({ id: 'u1', name: 'Sam' }))
    localStorage.setItem('gym_owner', 'u1')
    localStorage.setItem('gym_dirty', '1')
    localStorage.setItem('gym_sync', '{"rev":4,"ts":1}')
    files.state = { _ts: 9, workouts: [workout], routines: [{ id: 'r', name: 'Push', ex: [] }], bodyweight: [{ d: '2026-12-01', w: 80 }], onboarding: { complete: true } }
  })
  it('keeps every record, including what was never synced, and says what happened', async () => {
    const { S, user, needsMobileOnboarding } = (await start()).getState()
    expect(S.workouts).toEqual([workout])
    expect(S.routines[0].name).toBe('Push')
    expect(S.bodyweight).toHaveLength(1)
    expect(S.leftServer).toBe(true)
    expect(user).toBeNull()
    expect(needsMobileOnboarding).toBe(false)
  })
  it('forgets the token and the address, and asks the server for nothing', async () => {
    await start()
    expect(files.remote).toEqual({ mode: 'local' })
    expect(['gym_user', 'gym_owner', 'gym_dirty', 'gym_sync'].map(k => localStorage.getItem(k))).toEqual([null, null, null, null])
    expect(fetch).not.toHaveBeenCalled()
  })
  it('is the same phone on the next start', async () => {
    await start()
    const { S, user } = (await start()).getState()
    expect(S.workouts).toHaveLength(1)
    expect(user).toBeNull()
  })
})

it('a call to the server fails before it is a request', async () => {
  const { api, pairRedeem } = await import('./api.js')
  await expect(api('/api/me')).rejects.toThrow(/does not use the network/)
  await expect(pairRedeem('https://gym.example', 'ABC')).rejects.toThrow(/does not use the network/)
  expect(fetch).not.toHaveBeenCalled()
})
it('the Coach that needs a server or a key is never offered', async () => {
  const { coachAvailable } = await import('./coach.js')
  expect(coachAvailable({ coach: { enabled: true } }, { id: 'u' }, { mobile: true, coachMode: 'byok' })).toBe(false)
})
