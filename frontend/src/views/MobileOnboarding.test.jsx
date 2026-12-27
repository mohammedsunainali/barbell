// @vitest-environment happy-dom
import React, { act } from 'react'
import { createRoot } from 'react-dom/client'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { DEF, useStore } from '../store/useStore.js'
import { useUI } from '../store/useUI.js'
import { exercisePicker, confirmSheet } from '../sheets.jsx'
import { buildPlan } from '../lib/plan-builder.js'
import MobileOnboarding from './MobileOnboarding.jsx'
import { TermsReader } from './ServerConnect.jsx'

globalThis.IS_REACT_ACT_ENVIRONMENT = true
const nav = vi.hoisted(() => vi.fn())
vi.mock('react-router-dom', () => ({ useNavigate: () => nav }))
vi.mock('../sheets.jsx', () => ({ askAddDeviceData: vi.fn(), exercisePicker: vi.fn(), confirmSheet: vi.fn() }))

const DONE = { displayName: 'Sam', goals: ['Muscle Gain'], experience: 'Beginner', environment: 'Gym', daysPerWeek: 3, weekdays: [1, 3, 5], duration: 45 }
let host, root, realUpdate
const S = () => useStore.getState().S
const mount = (over = {}, props = {}) => {
  useStore.setState({ S: { ...structuredClone(DEF), ...over }, needsMobileOnboarding: true, chooseLocalMode: async () => useStore.setState(s => ({ needsMobileOnboarding: !s.S.onboarding.complete })) })
  act(() => root.render(<MobileOnboarding {...props} />))
}
const at = (step, answers = DONE, more = {}) => mount({ personalization: answers, onboarding: { version: 4, step, startedAt: 1, complete: false }, ...more })
const btn = label => [...host.querySelectorAll('button')].find(b => (b.getAttribute('aria-label') || b.textContent).startsWith(label))
const click = async label => { const b = btn(label); expect(b, label).toBeTruthy(); await act(async () => { b.click(); for (let i = 0; i < 20; i++) await Promise.resolve() }) }
const title = () => host.querySelector('h1').textContent
const type = (input, value) => act(() => {
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, value)
  input.dispatchEvent(new Event('input', { bubbles: true }))
})

beforeEach(() => {
  vi.useFakeTimers()
  nav.mockClear(); exercisePicker.mockClear(); confirmSheet.mockClear()
  realUpdate = useStore.getState().update
  window.matchMedia = vi.fn().mockReturnValue({ matches: false, addEventListener: vi.fn(), removeEventListener: vi.fn() })
  host = document.createElement('div'); document.body.appendChild(host); root = createRoot(host)
})
afterEach(() => {
  act(() => root.unmount()); host.remove()
  useStore.setState({ update: realUpdate })
  vi.useRealTimers(); vi.restoreAllMocks()
})

describe('splash and welcome', () => {
  it('leaves the splash on a timer, so an animation that never runs cannot hold it', () => {
    mount()
    expect(host.querySelector('.ob4-splash img').getAttribute('src')).toBe('/brand/barbell-icon-only.svg')
    act(() => vi.advanceTimersByTime(1100))
    expect(title()).toBe('Welcome to BARBELL')
    expect(host.textContent).toContain('No account needed.')
  })
  it('shortens the splash for reduced motion', () => {
    window.matchMedia.mockReturnValue({ matches: true, addEventListener: vi.fn(), removeEventListener: vi.fn() })
    mount()
    act(() => vi.advanceTimersByTime(300))
    expect(title()).toBe('Welcome to BARBELL')
  })
  it('opens Terms and Privacy without starting', async () => {
    const openSheet = vi.fn(); useUI.setState({ openSheet })
    mount(); act(() => vi.advanceTimersByTime(1100))
    await click('Terms'); await click('Privacy')
    expect(openSheet).toHaveBeenCalledTimes(2)
    expect(S().onboarding.startedAt).toBeUndefined()
    act(() => root.render(<TermsReader close={vi.fn()} />))
    expect([...host.querySelectorAll('button')].map(b => b.textContent)).toEqual(['I Understand'])
  })
})

describe('the whole flow', () => {
  it('goes from Get started to a saved plan without an account', async () => {
    mount(); act(() => vi.advanceTimersByTime(1100))
    await click('Get started')
    expect(title()).toBe('What should we call you?')
    type(host.querySelector('#ob4-name'), '  Zoë  ')
    await click('Continue'); expect(S().personalization.displayName).toBe('Zoë')
    expect(btn('Continue').disabled).toBe(true)
    await click('Muscle Gain'); await click('Fat Loss')
    expect(S().personalization.goals).toEqual(['Muscle Gain', 'Fat Loss'])
    await click('Continue'); await click('Beginner'); await click('Continue')
    await click('Home'); await click('Continue')
    expect(title()).toBe('What equipment can you use?')
    await click('Continue'); await click('3'); await click('Continue')
    await click('30'); await click('Continue')
    expect(title()).toBe('A few details about you'); await click('Skip')
    expect(title()).toBe('Anything to work around?'); await click('Skip')
    expect(title()).toBe('Which days suit you?'); await click('Build my plan')
    expect(title()).toBe('Zoë, here’s your plan')
    expect(S().routines).toEqual([])                       // a preview is only a preview
    await click('Use this plan')
    expect(title()).toBe('Your training starts here.')
    expect(S().routines).toHaveLength(3)
    expect(Object.values(S().week).flat().filter(Boolean)).toHaveLength(3)
    expect(S().onboarding).toMatchObject({ complete: true, mode: 'plan' })
    await click('Let’s get stronger')
    expect(nav).toHaveBeenCalledWith('/home', { replace: true })
    expect(useStore.getState().needsMobileOnboarding).toBe(false)
  })
})

describe('questions', () => {
  it('skips the name, and clears a half-typed one', async () => {
    at('name', { displayName: 'Sa' })
    await click('Skip')
    expect(S().personalization.displayName).toBe('')
    expect(title()).toBe('What are your fitness goals?')
  })
  it('keeps answers going back and coming in again', async () => {
    at('experience')
    await click('Back')
    expect(btn('Muscle Gain').getAttribute('aria-checked')).toBe('true')
    act(() => root.unmount()); root = createRoot(host)
    act(() => root.render(<MobileOnboarding />))
    expect(title()).toBe('What are your fitness goals?')
  })
  it('does not take a fourth goal', async () => {
    at('goals', { goals: ['Muscle Gain', 'Fat Loss', 'Bodybuilding'] })
    await click('General Fitness')
    expect(S().personalization.goals).toHaveLength(3)
  })
  it('wants as many days as were chosen', async () => {
    at('schedule')
    await click('Friday')
    expect(btn('Build my plan').disabled).toBe(true)
    await click('Use a spread week')
    expect(S().personalization.weekdays).toEqual([1, 3, 5])
    expect(btn('Build my plan').disabled).toBe(false)
  })
  it('logs one weigh-in for today however often the step is passed', async () => {
    at('body')
    type(host.querySelector('[aria-label="Body weight in kg"]'), '80,5')
    await click('Continue'); await click('Back'); await click('Continue')
    expect(S().bodyweight.map(b => b.w)).toEqual([80.5])
  })
  it('adds an exercise to avoid from the library and keeps it out of the plan', async () => {
    at('plan')
    const first = buildPlan(DONE).plan.sessions[0].ex[0].id
    act(() => root.unmount()); root = createRoot(host)
    at('prefs')
    exercisePicker.mockImplementation(cb => cb({ id: first }))
    await act(async () => [...host.querySelectorAll('.ob4-block')][1].querySelector('button').click())
    expect(S().personalization.avoidEx).toEqual([first])
    await click('Continue'); await click('Build my plan'); await click('Use this plan')
    expect(S().routines.flatMap(r => r.ex.map(e => e.id))).not.toContain(first)
  })
})

describe('the plan', () => {
  it('shows another plan without saving either', async () => {
    at('plan')
    const before = host.querySelector('.ob4-day ol').textContent
    await click('Show another')
    expect(host.querySelector('.ob4-day ol').textContent).not.toBe(before)
    expect(S().routines).toEqual([])
  })
  it('says so when saving fails, does not finish, and works on the second try', async () => {
    at('plan')
    let fail = true
    act(() => useStore.setState({ update: m => { if (fail) { fail = false; throw new Error('QuotaExceededError') } realUpdate(m) } }))
    await click('Use this plan')
    expect(host.querySelector('[role="alert"]').textContent).toContain('QuotaExceeded')
    expect(S().onboarding.complete).toBe(false)
    await click('Try again')
    expect(S().routines).toHaveLength(3)
    expect(title()).toBe('Your training starts here.')
  })
  it('lets someone set up by hand, and records that', async () => {
    at('plan')
    await click('Set up myself')
    expect(S().routines).toEqual([])
    expect(S().onboarding).toMatchObject({ complete: true, mode: 'manual' })
    expect(nav).toHaveBeenCalledWith('/plan', { replace: true })
  })
})

describe('building a new plan later', () => {
  const own = { routines: [{ id: 'mine', name: 'Mine', emoji: 'star', ex: [] }], week: { 1: ['mine'] }, personalization: DONE, onboarding: { version: 4, complete: true, mode: 'manual' } }
  const toPlan = async () => { for (let i = 0; i < 8; i++) await click(i === 7 ? 'Build my plan' : 'Continue') }
  it('starts at the goals and changes nothing until the plan is accepted', async () => {
    mount(own, { rebuild: true })
    expect(title()).toBe('What are your fitness goals?')
    await click('Fat Loss')
    expect(S().personalization).toEqual(DONE)
    await click('Back')
    expect(nav).toHaveBeenCalledWith(-1)
  })
  it('asks before replacing a week, and keeps the old routines', async () => {
    mount(own, { rebuild: true })
    await toPlan(); await click('Use this plan')
    expect(S().routines).toHaveLength(1)
    await act(async () => confirmSheet.mock.calls[0][0].onConfirm())
    expect(S().routines.map(r => r.id)).toContain('mine')
    expect(S().routines).toHaveLength(4)
    expect(JSON.stringify(S().week)).not.toContain('mine')
    expect(nav).toHaveBeenLastCalledWith('/plan', { replace: true })
  })
})
