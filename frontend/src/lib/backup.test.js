// @vitest-environment happy-dom
import { describe, expect, it } from 'vitest'
import { readBackup } from './backup.js'
import { DEF } from '../store/useStore.js'

const good = () => ({
  unit: 'lb', restSec: 120, week: { 1: 'r1', 3: ['r1'] }, bodyweight: [{ d: '2026-01-02', w: 80 }],
  routines: [{ id: 'r1', name: 'A', ex: [{ id: '0001', sets: 3, reps: 8 }] }],
  workouts: [{ id: 'w1', d: '2026-01-02', name: 'A', entries: [{ id: '0001', sets: [{ w: 60, r: 8, done: true }] }] }],
  coach: { consent: { version: 1 }, log: [{ id: 'l1' }] }, _ts: 5
})
const read = o => readBackup(typeof o === 'string' ? o : JSON.stringify(o), DEF)

describe('readBackup', () => {
  it('restores a real export unchanged, with defaults for what it does not mention', () => {
    const g = good(), out = read(g)
    for (const k of Object.keys(g)) expect(out[k]).toEqual(g[k])
    expect(out.favEx).toEqual([])
    expect(out.reminder).toEqual(DEF.reminder)
    expect(out.active).toBe(null)
  })

  it('takes a full default profile and hands back the same one', () => {
    expect(read(DEF)).toEqual(DEF)
  })

  it('never hands out the defaults themselves', () => {
    const out = read({ workouts: [], routines: [] })
    out.favEx.push('x'); out.week[1] = 'r'
    expect(DEF.favEx).toEqual([])
    expect(DEF.week).toEqual({})
  })

  // The file that used to be accepted and then crashed Home and Stats on every start.
  it('refuses objects where the lists belong', () => {
    expect(() => read({ workouts: {}, routines: {} })).toThrow('not a Barbell backup')
  })

  it.each([
    ['not JSON', '{"workouts": ['], ['null', 'null'], ['a list', '[]'], ['a string', '"hi"'],
    ['no workouts', { routines: [] }], ['no routines', { workouts: [] }],
    ['workouts as text', { workouts: 'x', routines: [] }],
    ['bodyweight as an object', { ...good(), bodyweight: {} }],
    ['favourites as text', { ...good(), favEx: 'x' }],
    ['the week as a list', { ...good(), week: [] }],
    ['notes as text', { ...good(), exNotes: 'x' }],
    ['a workout without a date', { ...good(), workouts: [{ id: 'w' }] }],
    ['a weigh-in without a date', { ...good(), bodyweight: [{ w: 80 }] }],
    ['entries as an object', { ...good(), workouts: [{ id: 'w', d: '2026-01-02', entries: {} }] }],
    ['sets as text', { ...good(), workouts: [{ id: 'w', d: '2026-01-02', entries: [{ id: '0001', sets: 'x' }] }] }],
    ['routine exercises as text', { ...good(), routines: [{ id: 'r', ex: 'x' }] }],
    ['the coach log as an object', { ...good(), coach: { log: {} } }]
  ])('refuses %s', (_, file) => {
    expect(() => read(file)).toThrow('not a Barbell backup')
  })

  it('drops entries that are not objects and fills in missing lists', () => {
    const out = read({
      workouts: [null, 7, { id: 'w1', d: '2026-01-02' }, { id: 'w2', d: '2026-01-03', entries: [null, { id: '0001' }] }],
      routines: [null, { id: 'r1', name: 'A' }], bodyweight: null
    })
    expect(out.workouts.map(w => w.entries)).toEqual([[], [{ id: '0001', sets: [] }]])
    expect(out.routines).toEqual([{ id: 'r1', name: 'A', ex: [] }])
    expect(out.bodyweight).toEqual([])
  })

  it('uses the default for a single setting of the wrong type', () => {
    const out = read({ ...good(), restSec: 'soon', lang: 3, sound: null })
    expect([out.restSec, out.lang, out.sound]).toEqual([DEF.restSec, DEF.lang, DEF.sound])
  })

  it('keeps a running session it can use and drops one it cannot', () => {
    expect(read({ ...good(), active: { name: 'A', entries: [{ id: '0001', sets: [] }] } }).active.name).toBe('A')
    expect(read({ ...good(), active: { name: 'A' } }).active).toBe(null)
    expect(read({ ...good(), active: 'x' }).active).toBe(null)
  })
})
