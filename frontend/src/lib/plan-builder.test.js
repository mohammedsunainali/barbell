import { describe, expect, it } from 'vitest'
import { EXIDX } from './exercises.js'
import { buildSessionEntries } from './session-start.js'
import { effectiveRoutineIds } from './history.js'
import {
  GOALS, LEVELS, PLACES, DURATIONS, LIMITS, KIT, KIT_FOR_PLACE, DEFAULT_DAYS,
  applyPlan, buildPlan, estimateMinutes, libraryEquipment, planInput, planProblem, planSaved, poolIds
} from './plan-builder.js'

const gym = { goals: ['Muscle Gain'], experience: 'Intermediate', environment: 'Gym', daysPerWeek: 4, duration: 60 }
const plan = p => { const r = buildPlan(p); expect(r.error).toBeUndefined(); return r.plan }
const ids = p => p.sessions.flatMap(s => s.ex.map(e => e.id))
const empty = () => ({ routines: [], week: {}, dayPlan: {}, workouts: [], exWeights: {}, bodyweight: [], unit: 'kg' })

describe('the exercise pool', () => {
  it('only names exercises that exist, with the equipment they are filed under', () => {
    expect(poolIds().filter(id => !EXIDX[id])).toEqual([])
    const everything = libraryEquipment(Object.keys(KIT))
    expect(poolIds().filter(id => !everything.includes(EXIDX[id].eq))).toEqual([])
  })
})

describe('every combination of answers', () => {
  // goals × levels × days × durations × {no kit, gym kit, dumbbells, bands}
  const kits = [[], KIT_FOR_PLACE.Gym, ['dumbbell'], ['band'], ['barbell'], ['kettlebell'], ['bar']]
  it('gives a valid plan that fits the time and uses only the equipment available', () => {
    const problems = []
    for (const goal of GOALS) for (const experience of LEVELS) for (const equipment of kits)
      for (let daysPerWeek = 1; daysPerWeek <= 6; daysPerWeek++) for (const duration of DURATIONS) {
        const label = [goal, experience, equipment.join('+') || 'none', daysPerWeek, duration].join(' / ')
        const r = buildPlan({ goals: [goal], experience, environment: 'Home', equipment, daysPerWeek, duration })
        if (!r.ok) { problems.push(label + ': ' + r.error); continue }
        const bad = planProblem(r.plan)
        if (bad) problems.push(label + ': ' + bad)
        const allowed = libraryEquipment(equipment)
        const wrong = ids(r.plan).filter(id => !allowed.includes(EXIDX[id].eq))
        if (wrong.length) problems.push(label + ': needs ' + wrong.map(id => EXIDX[id].eq))
        if (r.plan.sessions.some(s => s.minutes > duration)) problems.push(label + ': too long')
        if (r.plan.sessions.length !== daysPerWeek || r.plan.schedule.length !== daysPerWeek) problems.push(label + ': wrong number of days')
      }
    expect(problems).toEqual([])
  })

  it('uses a longer session for more work', () => {
    const work = duration => plan({ ...gym, duration }).sessions[0].ex.reduce((n, e) => n + e.sets, 0)
    expect(work(20)).toBeLessThan(work(45))
    expect(work(45)).toBeLessThan(work(90))
  })
})

describe('the answers change the plan', () => {
  it('is the same plan for the same answers', () => expect(plan(gym)).toEqual(plan({ ...gym })))
  it('trains for the first goal', () => {
    const main = goals => plan({ ...gym, goals }).sessions[0].ex[0]
    expect(main(['Strength & Conditioning', 'Fat Loss']).reps).toBeLessThan(main(['Fat Loss', 'Strength & Conditioning']).reps)
  })
  it('keeps beginners off the barbell lifts and off low reps', () => {
    const p = plan({ ...gym, experience: 'Beginner', goals: ['Strength & Conditioning'] })
    expect(ids(p)).not.toContain('0043')
    expect(ids(p)).not.toContain('0032')
    expect(p.sessions.flatMap(s => s.ex).filter(e => e.mode === 'reps').every(e => e.repsMin >= 8)).toBe(true)
  })
  it('stays full-body without weights, where a pull day would be one exercise', () => {
    const p = plan({ goals: ['General Fitness'], experience: 'Advanced', environment: 'Home', equipment: [], daysPerWeek: 6, duration: 60 })
    expect(p.sessions.some(s => /push|pull|upper/i.test(s.key))).toBe(false)
    expect(p.sessions.every(s => s.ex.length >= 4)).toBe(true)
  })
  it('gives a beginner at most four hard days, even on six', () => {
    const p = plan({ ...gym, experience: 'Beginner', daysPerWeek: 6 })
    expect(p.sessions.filter(s => !['engine', 'mobility'].includes(s.key))).toHaveLength(4)
  })
  it('uses the chosen weekdays, in week order', () => {
    expect(plan({ ...gym, daysPerWeek: 3, weekdays: [6, 0, 2] }).schedule.map(x => x.day)).toEqual([2, 6, 0])
    expect(buildPlan({ ...gym, daysPerWeek: 3, weekdays: [6, 0, 2] }, { weekStart: 0 }).plan.schedule.map(x => x.day)).toEqual([0, 2, 6])
  })
  it('falls back to a spread week when the days do not match the count', () => {
    expect(plan({ ...gym, daysPerWeek: 3, weekdays: [1] }).schedule.map(x => x.day)).toEqual(DEFAULT_DAYS[3])
  })
  it('leaves out avoided exercises and brings in preferred ones', () => {
    const first = plan(gym).sessions[0].ex[0].id
    expect(ids(plan({ ...gym, avoidEx: [first] }))).not.toContain(first)
    expect(ids(plan({ ...gym, preferEx: ['0313'] }))).toContain('0313')
    expect(ids(plan({ ...gym, preferEx: ['0313'], avoidEx: ['0313'] }))).not.toContain('0313')
  })
  it('never brings in a preferred exercise the person has no equipment for', () => {
    expect(ids(plan({ ...gym, environment: 'Home', equipment: [], preferEx: ['0025'] }))).not.toContain('0025')
  })
  it('shows a different plan for another variant, and the first again when it comes round', () => {
    expect(ids(plan({ ...gym, planVariant: 1 }))).not.toEqual(ids(plan(gym)))
    expect(plan({ ...gym, planVariant: 1 }).id).not.toBe(plan(gym).id)
  })
})

describe('limitations', () => {
  const heavy = { knees: ['0043', '0739', '1760', '0381', '2368', '0585', '1160'], 'lower back': ['0043', '0085', '0032', '1459', '0027'], shoulders: ['0025', '0426', '0334'], wrists: ['0662', '0493', '0630'], impact: ['1160', '3361'] }
  it.each(LIMITS)('%s: the exercises that load it hardest are gone, and the week still works', limit => {
    for (const experience of LEVELS) for (const equipment of [[], KIT_FOR_PLACE.Gym]) for (const goal of GOALS) {
      const p = plan({ ...gym, goals: [goal], experience, equipment, limits: [limit] })
      expect(ids(p).filter(id => heavy[limit].includes(id))).toEqual([])
    }
  })
  it('says so, without sounding like a doctor', () => {
    expect(plan({ ...gym, limits: ['knees'] }).reasons.join(' ')).toMatch(/knees.*not medical advice/)
  })
})

describe('honesty', () => {
  it('never guesses a weight', () => {
    expect(plan(gym).sessions.flatMap(s => s.ex).filter(e => e.weight)).toEqual([])
    expect(plan(gym).reasons.join(' ')).toMatch(/Weights start empty/)
  })
  it('never calls itself AI or promises a result', () => {
    const text = GOALS.flatMap(g => plan({ ...gym, goals: [g] }).reasons).join(' ')
    expect(text).not.toMatch(/\bAI\b|guarantee|optimal|will (gain|lose)/i)
  })
})

describe('damaged or missing answers', () => {
  it('still plans a week with nothing answered', () => expect(plan({}).sessions).toHaveLength(3))
  it('ignores values it does not know', () => {
    const q = planInput({ goals: ['x', ...GOALS], daysPerWeek: 99, duration: 7, equipment: ['jetpack'], weekdays: ['a'], limits: ['soul'], avoidEx: ['nope'], experience: 'God', environment: 'Moon' })
    expect(q).toMatchObject({ goals: GOALS.slice(0, 3), days: 6, minutes: 45, kit: [], limits: [], avoid: [], level: 0, place: 'Home' })
  })
  it('assumes gym equipment in a gym when none was picked', () => expect(planInput({ environment: 'Gym' }).kit).toEqual(KIT_FOR_PLACE.Gym))
  it('treats "no equipment" as an answer, not as missing', () => expect(planInput({ environment: 'Gym', equipment: [] }).kit).toEqual([]))
  it('says when the choices leave nothing to train', () => {
    const r = buildPlan({ environment: 'Home', equipment: [], avoidEx: poolIds() })
    expect(r.ok).toBe(false)
    expect(r.error).toMatch(/not enough exercises/)
  })
  it('works for every place', () => PLACES.forEach(environment => plan({ environment })))
})

describe('saving', () => {
  it('creates the routines, puts them on their days, and reads back as saved', () => {
    const s = empty(), p = plan(gym)
    expect(applyPlan(s, p)).toEqual({ added: 4, kept: [] })
    expect(planSaved(s, p)).toBe(true)
    expect(Object.keys(s.week).map(Number)).toEqual(DEFAULT_DAYS[4])
    expect(effectiveRoutineIds(s, '2026-12-28')).toHaveLength(1)   // a Monday
  })
  it('changes nothing when it runs again', () => {
    const s = empty(), p = plan(gym)
    applyPlan(s, p)
    const once = JSON.stringify(s)
    expect(applyPlan(s, p).added).toBe(0)
    expect(JSON.stringify(s)).toBe(once)
  })
  it('never moves or edits what is already there', () => {
    const mine = { id: 'mine', name: 'My day', ex: [{ id: '0025', sets: 5, reps: 5, weight: 80 }] }
    const s = { ...empty(), routines: [mine], week: { 1: ['mine'] } }, p = plan(gym)
    expect(applyPlan(s, p).kept).toEqual([1])
    expect(s.week[1]).toEqual(['mine'])
    expect(s.routines[0]).toEqual({ id: 'mine', name: 'My day', ex: [{ id: '0025', sets: 5, reps: 5, weight: 80 }] })
    expect(planSaved(s, p, [1])).toBe(true)
  })
  it('takes over the week only when told to, and keeps the routines', () => {
    const s = { ...empty(), routines: [{ id: 'mine', name: 'My day', ex: [{ id: '0025', sets: 5, reps: 5 }] }], week: { 0: ['mine'], 1: ['mine'] } }
    applyPlan(s, plan(gym), { replaceWeek: true })
    expect(s.week[0]).toBeUndefined()
    expect(s.routines.some(r => r.id === 'mine')).toBe(true)
  })
  it('reuses a day whose only routine was deleted', () => {
    const s = { ...empty(), week: { 1: ['gone'] } }
    expect(applyPlan(s, plan(gym)).kept).toEqual([])
  })
  it('refuses a broken plan before touching anything', () => {
    const p = structuredClone(plan(gym)); p.sessions[1].ex[0].id = 'nope'
    const s = empty()
    expect(() => applyPlan(s, p)).toThrow(/Unknown exercise/)
    expect(s.routines).toEqual([])
  })
  it('notices when a routine did not land', () => {
    const s = empty(), p = plan(gym)
    applyPlan(s, p); s.routines.pop()
    expect(planSaved(s, p)).toBe(false)
  })
  it('can be started as a workout straight away', () => {
    const s = empty(), p = plan(gym)
    applyPlan(s, p)
    s.routines.forEach(r => buildSessionEntries(s, r).forEach((e, i) => {
      expect(e.sets).toHaveLength(r.ex[i].sets)
      if (r.ex[i].mode === 'reps') expect(e.sets.every(x => x.r > 0)).toBe(true)
    }))
  })
})

describe('time estimate', () => {
  it('counts sets, rest and setup', () => {
    expect(estimateMinutes([])).toBe(0)
    expect(estimateMinutes([{ id: '0025', sets: 3, reps: 10, restSec: 90 }])).toBe(9)
    expect(estimateMinutes([{ id: '0685', sets: 1, min: 20, mode: 'cardio' }])).toBe(24)
  })
})
