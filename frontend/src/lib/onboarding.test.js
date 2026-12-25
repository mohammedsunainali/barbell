import { describe, expect, it, vi } from 'vitest'
import { buildPlan } from './plan-builder.js'
import { STEPS, REBUILD_STEPS, answered, cleanName, finished, needsOnboarding, nextStep, prevStep, progressOf, resumeStep, savePlan, toggleGoal, withDays, NAME_MAX } from './onboarding.js'

const answers = { displayName: 'Sam', goals: ['Muscle Gain'], experience: 'Beginner', environment: 'Home', equipment: ['dumbbell'], daysPerWeek: 3, weekdays: [1, 3, 5], duration: 30 }
const plan = () => buildPlan(answers).plan
const makeStore = (S = {}) => {
  let state = { routines: [], week: {}, dayPlan: {}, workouts: [], personalization: {}, onboarding: { version: 4, step: 'plan', startedAt: 1 }, ...S }
  return { get: () => state, update: vi.fn(mut => { const next = structuredClone(state); mut(next); state = next }) }
}

describe('steps', () => {
  it('goes forward and back through every step without leaving either end', () => {
    STEPS.slice(0, -1).forEach((s, i) => { expect(nextStep(s)).toBe(STEPS[i + 1]); expect(prevStep(STEPS[i + 1])).toBe(s) })
    expect(nextStep('plan')).toBe('plan')
    expect(prevStep('welcome')).toBe('welcome')
  })
  it('counts questions, not the welcome screen', () => {
    expect(progressOf('name')).toEqual({ position: 1, total: STEPS.length - 1 })
    expect(progressOf('plan', REBUILD_STEPS)).toEqual({ position: REBUILD_STEPS.length, total: REBUILD_STEPS.length })
  })
  it('asks for an answer only where the plan needs one', () => {
    const open = STEPS.filter(s => answered(s, {}))
    expect(open).toEqual(['welcome', 'name', 'body', 'prefs', 'plan'])
    expect(STEPS.every(s => answered(s, answers))).toBe(true)
    expect(answered('equipment', { equipment: [] })).toBe(true)
    expect(answered('schedule', { daysPerWeek: 3, weekdays: [1, 3] })).toBe(false)
  })
})

describe('resuming', () => {
  it.each([
    ['a new install', undefined, 'welcome'],
    ['version 4', { version: 4, step: 'minutes' }, 'minutes'],
    ['version 4 with a step it does not know', { version: 4, step: 'quiz' }, 'welcome'],
    ['version 3 before Get started', { version: 3, step: 2, legal: null }, 'welcome'],
    ['version 3 on the name', { version: 3, step: 3, legal: {} }, 'name'],
    ['version 3 on the goal', { version: 3, step: 4, legal: {} }, 'goals'],
    ['version 3 killed on the fake Preparing screen', { version: 3, step: 5, legal: {} }, 'experience'],
    ['an older version', { version: 2, step: 9, legal: {} }, 'experience'],
    ['damaged', { version: 3, step: 'x', legal: {} }, 'name']
  ])('%s', (_, ob, step) => expect(resumeStep(ob)).toBe(step))

  it('is shown to new people and to interrupted runs, never to someone already training', () => {
    expect(needsOnboarding(undefined, false)).toBe(true)
    expect(needsOnboarding({ version: 3, step: 1, legal: null }, true)).toBe(false)
    expect(needsOnboarding({ version: 3, step: 4, legal: {} }, true)).toBe(true)
    expect(needsOnboarding({ version: 4, startedAt: 1 }, true)).toBe(true)
    expect(needsOnboarding({ version: 3, complete: true }, false)).toBe(false)
  })
})

describe('answers', () => {
  it('trims a name, keeps its script, and drops characters that would break the layout', () => {
    expect(cleanName('  Zoë   de  Vries ')).toBe('Zoë de Vries')
    expect(cleanName('महेश')).toBe('महेश')
    expect(cleanName('a\u202Eb\nc')).toBe('a b c')
    expect(cleanName('   ')).toBe('')
    expect([...cleanName('🏋'.repeat(90))]).toHaveLength(NAME_MAX)
  })
  it('keeps goals in the order they were tapped, three at most', () => {
    let g = []
    for (const x of ['Fat Loss', 'Muscle Gain', 'General Fitness', 'Bodybuilding']) g = toggleGoal(g, x)
    expect(g).toEqual(['Fat Loss', 'Muscle Gain', 'General Fitness'])
    expect(toggleGoal(g, 'Fat Loss')).toEqual(['Muscle Gain', 'General Fitness'])
  })
  it('spreads the days when their number changes and keeps them when it does not', () => {
    expect(withDays({}, 3).weekdays).toEqual([1, 3, 5])
    expect(withDays({ weekdays: [0, 2, 6] }, 3).weekdays).toEqual([0, 2, 6])
    expect(withDays({ weekdays: [0, 2, 6] }, 2).weekdays).toEqual([1, 4])
  })
})

describe('saving the plan', () => {
  const durable = () => { let file = null; return { save: vi.fn(async s => { file = structuredClone(s) }), load: vi.fn(async () => file) } }

  it('creates the routines, sets the equipment, and finishes only after the read-back', async () => {
    const store = makeStore(), disk = durable()
    disk.load.mockImplementation(async () => { expect(store.get().onboarding.complete).toBeFalsy(); return store.get() })
    await savePlan({ store, durable: disk, plan: plan(), answers, finish: finished('plan') })
    const s = store.get()
    expect(s.routines).toHaveLength(3)
    expect(s.onboarding).toMatchObject({ complete: true, version: 4, mode: 'plan' })
    expect(s.equipProfiles[0].equipment).toEqual(['body weight', 'dumbbell'])
    expect(s.personalization.displayName).toBe('Sam')
  })
  it('does not finish when the phone did not keep the file, and a retry adds nothing twice', async () => {
    const store = makeStore(), disk = durable()
    disk.load.mockResolvedValueOnce(null)
    const go = () => savePlan({ store, durable: disk, plan: plan(), answers, finish: finished('plan') })
    await expect(go()).rejects.toThrow(/free storage/)
    expect(store.get().onboarding.complete).toBeFalsy()
    await go()
    expect(store.get().routines).toHaveLength(3)
    expect(store.get().equipProfiles).toHaveLength(1)
    expect(store.get().onboarding.complete).toBe(true)
  })
  it('does not finish when the store refuses the write', async () => {
    const store = makeStore()
    store.update.mockImplementation(() => { throw new Error('QuotaExceededError') })
    await expect(savePlan({ store, durable: null, plan: plan(), answers, finish: finished('plan') })).rejects.toThrow()
    expect(store.get().onboarding.complete).toBeFalsy()
  })
  it('leaves an equipment profile the person chose in charge', async () => {
    const store = makeStore({ equipProfiles: [{ id: 'mine', name: 'Hotel', equipment: [] }], activeEquipId: 'mine' })
    await savePlan({ store, durable: null, plan: plan(), answers })
    expect(store.get().activeEquipId).toBe('mine')
    expect(store.get().equipProfiles.map(p => p.id)).toEqual(['mine', 'eq-plan'])
  })
})
