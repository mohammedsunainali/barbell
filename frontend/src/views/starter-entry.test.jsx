// @vitest-environment happy-dom
// Without a routine, Home leads to the plan builder (or to Plan, by hand) and Plan keeps the starter
// chooser. Neither may create a routine as a side effect of being opened.
import React, { act } from 'react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createRoot } from 'react-dom/client'
import { useStore } from '../store/useStore.js'
import { starterPlanSheet } from '../sheets.jsx'
import Home from './Home.jsx'
import Plan from './Plan.jsx'

const navigate = vi.fn()
vi.mock('react-router-dom', () => ({ useNavigate: () => navigate }))
vi.mock('../sheets.jsx', () => ({
  starterPlanSheet: vi.fn(), bwSheet: vi.fn(), goalSheet: vi.fn(), dayOverrideSheet: vi.fn(),
  calendarSheet: vi.fn(), menuSheet: vi.fn(), exerciseDetailSheet: vi.fn(), startFlow: vi.fn(), bwDeltaColor: () => '',
  dayAssignSheet: vi.fn(), planToolsSheet: vi.fn(),
}))

let host, root
beforeEach(() => {
  globalThis.IS_REACT_ACT_ENVIRONMENT = true
  starterPlanSheet.mockClear()
  navigate.mockClear()
  useStore.setState(s => ({ S: { ...s.S, routines: [], week: {}, active: null }, user: null }))
  host = document.createElement('div')
  document.body.appendChild(host)
  root = createRoot(host)
})
afterEach(() => {
  act(() => root.unmount())
  host.remove()
})

const starterButton = () => [...host.querySelectorAll('button')].find(b => b.textContent === 'Load starter plan')

describe('Home empty state', () => {
  const button = text => [...host.querySelectorAll('button')].find(b => b.textContent.startsWith(text))
  it('leads to the plan builder, or to Plan by hand, and creates nothing', () => {
    act(() => root.render(<Home />))
    act(() => button('Build my plan').click())
    expect(navigate).toHaveBeenLastCalledWith('/plan/new')
    act(() => button('Plan your workout').click())
    expect(navigate).toHaveBeenLastCalledWith('/plan')
    expect(starterPlanSheet).not.toHaveBeenCalled()
    expect(useStore.getState().S.routines).toEqual([])
  })
  it('asks for days, not a new plan, once there are routines', () => {
    useStore.setState(s => ({ S: { ...s.S, routines: [{ id: 'r', name: 'Mine', emoji: 'star', ex: [{ id: '0025' }] }] } }))
    act(() => root.render(<Home />))
    expect(button('Build my plan')).toBeFalsy()
    expect(host.textContent).toContain('No days planned')
  })
})

describe('Plan empty state', () => {
  it('opens the starter plan chooser instead of loading one plan blind', () => {
    act(() => root.render(<Plan />))
    const button = starterButton()
    expect(button).toBeTruthy()

    act(() => { button.click() })
    expect(starterPlanSheet).toHaveBeenCalledTimes(1)
  })

  it('drops the offer once the user has routines', () => {
    useStore.setState(s => ({ S: { ...s.S, routines: [{ id: 'r', name: 'Mine', emoji: 'star', ex: [] }] } }))
    act(() => root.render(<Plan />))
    expect(starterButton()).toBeFalsy()
  })
})
