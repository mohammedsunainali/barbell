// @vitest-environment happy-dom
// Home starts today's planned session in one tap, and so does the Start button in the tab bar. So
// on a planned day a freestyle session and the other routines need a door of their own: "Add extra
// workout". It must exist in every state but a running workout, and start nothing by itself.
import React, { act } from 'react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createRoot } from 'react-dom/client'
import { useStore } from '../store/useStore.js'
import { startFlow, menuSheet } from '../sheets.jsx'
import Home from './Home.jsx'

const nav = vi.fn()
vi.mock('react-router-dom', () => ({ useNavigate: () => nav }))
vi.mock('../sheets.jsx', () => ({
  starterPlanSheet: vi.fn(), bwSheet: vi.fn(), goalSheet: vi.fn(), dayOverrideSheet: vi.fn(),
  menuSheet: vi.fn(), exerciseDetailSheet: vi.fn(), calendarSheet: vi.fn(), startFlow: vi.fn(), bwDeltaColor: () => '',
}))

const routines = [{ id: 'r1', name: 'Push', emoji: null, ex: [{ id: '0025' }] }]

let host, root
beforeEach(() => {
  globalThis.IS_REACT_ACT_ENVIRONMENT = true
  nav.mockClear(); startFlow.mockClear(); menuSheet.mockClear()
  host = document.createElement('div')
  document.body.appendChild(host)
  root = createRoot(host)
})
afterEach(() => { act(() => root.unmount()); host.remove() })

// Every weekday points at a routine and the weigh-in is off: today is always planned, and the
// weigh-in sheet's own way through to the Start screen never opens.
const setS = (over = {}) => useStore.setState(s => ({
  S: {
    ...s.S, routines, dayPlan: {}, workouts: [], active: null, weighIn: false,
    week: { 0: ['r1'], 1: ['r1'], 2: ['r1'], 3: ['r1'], 4: ['r1'], 5: ['r1'], 6: ['r1'] }, ...over,
  },
  user: null,
}))
const mount = () => act(() => root.render(<Home />))
const door = () => [...host.querySelectorAll('button')].find(b => b.textContent.includes('Add extra workout'))

describe('Home — the way to the Start screen when a plan already owns today', () => {
  it('offers the door on a planned day, where the Start button would start the plan', () => {
    setS(); mount()
    expect(door()).toBeTruthy()
  })

  it('offers freestyle and a new routine, and starts nothing by itself', () => {
    setS(); mount()
    act(() => door().click())
    const { items } = menuSheet.mock.calls[0][0]
    expect(startFlow).not.toHaveBeenCalled()
    expect(items.map(i => i.label)).toEqual(['Freestyle workout', 'Create a routine'])
    items[0].onClick()
    expect(startFlow).toHaveBeenCalledWith([])
  })

  it('can add another routine to today’s session, keeping the planned one first', () => {
    setS({ routines: [...routines, { id: 'r2', name: 'Core', emoji: null, ex: [{ id: '0025' }] }] }); mount()
    act(() => door().click())
    menuSheet.mock.calls[0][0].items.find(i => i.label.startsWith('Add to today')).onClick()
    menuSheet.mock.calls[1][0].items[0].onClick()
    expect(startFlow).toHaveBeenCalledWith(['r1', 'r2'])
  })

  it('is still there on a rest day, where freestyle is the only thing left to start', () => {
    setS({ week: {} }); mount()
    expect(door()).toBeTruthy()
  })

  it('goes away once a session is running — that screen resumes it, it does not choose', () => {
    setS({ active: { id: 'a', name: 'Push', start: Date.now(), cur: 0, entries: [] } })
    mount()
    expect(door()).toBeFalsy()
  })
})
