import { describe, expect, it } from 'vitest'
import { homeState, weekProgress } from './home-state.js'

const FRI = '2026-12-25'
const ex = [{ id: '0025', sets: 3, reps: 10, rest: 90 }]
const push = { id: 'p', name: 'Push', ex }, pull = { id: 'l', name: 'Pull', ex: [...ex, { id: '0027', sets: 3, reps: 10 }] }
const S = over => ({ routines: [push, pull], week: { 5: ['p'], 1: ['l'] }, dayPlan: {}, workouts: [], active: null, weekStart: 1, ...over })
const log = (d, ...ids) => ({ id: d + ids, d, routineIds: ids, entries: [] })

describe('homeState', () => {
  it('shows today’s session with a size and a length', () => {
    const h = homeState(S(), FRI)
    expect(h).toMatchObject({ kind: 'planned', exercises: 1, moved: false, doneToday: null })
    expect(h.minutes).toBeGreaterThan(0)
  })
  it('puts a running workout first', () => expect(homeState(S({ active: { id: 'a', entries: [] } }), FRI).kind).toBe('active'))
  it('is done once today’s session is logged, and names the next one', () => {
    expect(homeState(S({ workouts: [log(FRI, 'p')] }), FRI)).toMatchObject({ kind: 'done', next: { iso: '2026-12-28' } })
  })
  it('still offers the second of two sessions planned for one day', () => {
    const h = homeState(S({ week: { 5: ['p', 'l'] }, workouts: [log(FRI, 'p')] }), FRI)
    expect(h.kind).toBe('planned')
    expect(h.routines.map(r => r.id)).toEqual(['l'])
    expect(h.doneToday).toBeTruthy()
  })
  it('takes a freestyle or older session as the day’s training', () => {
    expect(homeState(S({ workouts: [log(FRI)] }), FRI).kind).toBe('done')
    expect(homeState(S({ workouts: [{ id: 'x', d: FRI, entries: [] }] }), FRI).kind).toBe('done')
  })
  it('says when a session was moved here', () => expect(homeState(S({ dayPlan: { [FRI]: 'l' } }), FRI)).toMatchObject({ kind: 'planned', moved: true }))
  it('tells a skipped day from a rest day', () => {
    expect(homeState(S({ dayPlan: { [FRI]: 'rest' } }), FRI)).toMatchObject({ kind: 'rest', skipped: true })
    expect(homeState(S({ week: { 1: ['l'] } }), FRI)).toMatchObject({ kind: 'rest', skipped: false })
  })
  it('knows an empty routine, a plan with no days, and no plan', () => {
    expect(homeState(S({ routines: [{ id: 'p', name: 'New', ex: [] }] }), FRI).kind).toBe('empty')
    expect(homeState(S({ week: {} }), FRI).kind).toBe('unscheduled')
    expect(homeState(S({ routines: [], week: {} }), FRI).kind).toBe('none')
  })
  it('ignores a day that points at a deleted routine', () => expect(homeState(S({ week: { 5: ['gone'] } }), FRI).kind).toBe('unscheduled'))
})

it('counts days, not sessions, and only plans that can be trained', () => {
  const s = S({ week: { 1: ['l'], 3: ['gone'], 5: ['p', 'l'] }, workouts: [log(FRI, 'p'), log(FRI, 'l'), log('2026-12-20', 'p')] })
  expect(weekProgress(s, FRI)).toEqual({ done: 1, planned: 2 })
})
