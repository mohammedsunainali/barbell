// Writes what the web engine answers for a few hundred random situations. The Swift port has to give
// the same answers (GoldenTests). Same seed, same file:  node ios-native/scripts/golden.mjs
import { writeFileSync } from 'node:fs'
const L = '../../frontend/src/lib/'
const { CATALOGUE, isAssisted } = await import(L + 'exercises.js')
const H = await import(L + 'history.js')
const P = await import(L + 'progression.js')
const { buildCombinedEntries } = await import(L + 'session-merge.js')
const { buildCompletedWorkout } = await import(L + 'finish-workout.js')
const { best1RM } = await import(L + 'onerm.js')
const { fatigueOf, strengthOf } = await import(L + 'recovery.js')
const { loadOfWorkouts } = await import(L + 'muscles.js')
const { exerciseHistory } = await import(L + 'exercise-history.js')
const { strengthExerciseRows } = await import(L + 'strength-exercises.js')
const { effortSummary } = await import(L + 'effort.js')
const { homeState, weekProgress } = await import(L + 'home-state.js')
const { buildPlan, applyPlan, GOALS, LEVELS, PLACES, DURATIONS, LIMITS, KIT, poolIds, estimateMinutes } = await import(L + 'plan-builder.js')
const { convertStateUnit } = await import(L + 'units.js')
const { supersetFlowStep, nextUnfinishedUnit, restSecFor } = await import(L + 'supersetFlow.js')

let seed = 20261225
const rnd = () => { seed = (seed + 0x6D2B79F5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296 }
const int = (a, b) => a + Math.floor(rnd() * (b - a + 1)), pick = a => a[int(0, a.length - 1)], chance = p => rnd() < p
const some = (a, n) => [...a].sort(() => rnd() - 0.5).slice(0, n)
const TODAY = '2026-12-23', NOW = new Date('2026-12-23T12:00:00Z').getTime()
const back = n => new Date(NOW - n * 86400000).toISOString().slice(0, 10)
const of = f => CATALOGUE.filter(f)
const kinds = { loaded: of(e => ['barbell', 'dumbbell', 'cable'].includes(e.eq)), body: of(e => e.eq === 'body weight' && e.bp !== 'cardio'), cardio: of(e => e.bp === 'cardio'), helped: of(e => isAssisted(e)), band: of(e => e.eq === 'band') }

function config() {
  const kind = pick(['loaded', 'loaded', 'loaded', 'loaded', 'body', 'body', 'cardio', 'helped', 'band'])
  const id = pick(kinds[kind]).id
  if (kind === 'cardio') return { id, sets: int(1, 2), min: int(5, 40), speed: int(4, 14) }
  if (chance(0.15)) return { id, sets: int(2, 4), sec: int(4, 18) * 5, weight: 0, mode: 'time', ...(chance(0.6) ? { prog: 'time' } : {}) }
  const side = chance(0.2), c = { id, sets: int(2, 5), reps: int(5, 12) * (side ? 2 : 1), weight: chance(0.5) ? int(2, 40) * 2.5 : 0, mode: 'reps' }
  if (side) c.side = true
  if (chance(0.7)) c.prog = pick(P.POLICIES_FOR.reps)
  if (chance(0.5)) c.repsMin = Math.max(1, c.reps - int(1, 6))
  if (chance(0.2)) c.repsMax = c.reps + int(1, 4)
  if (chance(0.2)) c.inc = pick([1, 1.25, 2, 2.5, 5, 10])
  if (chance(0.2)) c.warmupSets = int(1, 3)
  if (chance(0.15)) c.deloadFactor = pick([0.8, 0.85, 0.95])
  if (chance(0.1)) c.restSec = pick([30, 60, 120, 180])
  if (chance(0.12)) c.intensifier = pick([{ type: 'dropset', count: int(1, 3), pct: pick([10, 20, 25]) }, { type: 'restpause', totalReps: int(8, 20), restSec: 15 }])
  if (kind === 'body' && chance(0.5)) c.bodyweight = chance(0.8)
  return c
}
// Someone really training: mostly what was asked, sometimes short, sometimes extra.
function perform(e) {
  const miss = chance(0.35)
  e.sets.forEach(s => {
    const done = !chance(miss ? 0.2 : 0.03)
    if (s.sides) { for (const k of ['L', 'R']) { s.sides[k].done = done && !chance(0.05); if (miss) s.sides[k].r = Math.max(0, s.sides[k].r - int(0, 2)) } s.r = s.sides.L.r + s.sides.R.r; s.w = Math.max(s.sides.L.w, s.sides.R.w); s.done = s.sides.L.done && s.sides.R.done }
    else { s.done = done; if (miss && s.r) s.r = Math.max(0, s.r - int(0, 3)); if (miss && s.sec) s.sec = Math.max(5, s.sec - int(0, 10)) }
    if (!s.sides && s.w === 0 && chance(0.4)) s.w = int(1, 30) * 2.5
    if (chance(0.3) && !s.sides) s[chance(0.5) ? 'rir' : 'rpe'] = chance(0.5) ? int(0, 4) : int(6, 10)
  })
  if (chance(0.1)) { const s = { ...e.sets.at(-1) }; delete s.sides; e.sets.push(s) }
}
function state(i) {
  const S = { unit: i % 5 === 4 ? 'lb' : 'kg', restSec: 90, weekStart: i % 3 ? 1 : 0, routines: [], week: {}, dayPlan: {}, workouts: [], bodyweight: i % 2 ? [{ d: back(20), w: 81.3 }, { d: back(2), w: 80.4 }] : [], exWeights: {}, customEx: [], barWeights: {}, exNotes: {} }
  for (let r = 0; r < int(1, 3); r++) {
    const ex = []; while (ex.length < int(2, 5)) { const c = config(); if (!ex.some(e => e.id === c.id)) ex.push(c) }
    if (ex.length > 2 && chance(0.4)) { ex[0].sg = 'g'; ex[1].sg = 'g' }
    S.routines.push({ id: 'r' + r, name: 'Routine ' + r, ex, ...(chance(0.2) ? { prog: pick(['double', 'greyskull']) } : {}), ...(chance(0.1) ? { excludeFromProgression: true } : {}) })
  }
  S.routines.forEach((r, n) => { S.week[(n * 2 + 1) % 7] = [r.id] })
  if (chance(0.3)) S.dayPlan[TODAY] = pick(['rest', 'r0'])
  const n = int(0, 9)
  for (let k = n; k > 0; k--) {
    const r = pick(S.routines), d = back(k * int(1, 3)), start = new Date(d + 'T17:00:00Z').getTime()
    if (S.workouts.length && S.workouts.at(-1).d > d) continue
    const A = { id: 'w' + k, d, start, routineIds: [r.id], name: r.name, bw: chance(0.3) ? 80 : null, entries: buildCombinedEntries(S, [r.id]).entries }
    A.entries.forEach(perform)
    const w = buildCompletedWorkout(A, { end: start + 3000000 })
    if (!w.entries.length) continue
    if (chance(0.15)) w.entries.forEach(e => { delete e.target })     // the oldest records had none
    w.vol = H.workoutVolume(w)
    w.entries.forEach(e => { const mx = H.bestWeightForEntry(e); if (mx > 0 && chance(0.5)) S.exWeights[e.id] = { w: mx, d: w.d } })
    S.workouts.push(w)
  }
  return JSON.parse(JSON.stringify(S))
}

const states = Array.from({ length: 70 }, (_, i) => {
  const S = state(i), ids = [...new Set([...S.routines.flatMap(r => r.ex.map(e => e.id)), ...S.workouts.flatMap(w => w.entries.map(e => e.id))])]
  const bw = S.bodyweight.at(-1), opts = { unit: S.unit, ...(bw ? { bodyweightKg: bw.w * (S.unit === 'lb' ? 0.45359237 : 1) } : {}) }
  const h = homeState(S, TODAY), combined = buildCombinedEntries(S, S.routines.map(r => r.id)).entries
  const running = JSON.parse(JSON.stringify(combined)); running.forEach(e => e.sets.forEach(s => { s.done = chance(0.6) }))
  const units = H.supersetUnits(running)
  return { S, out: {
    entries: combined,
    exercises: Object.fromEntries(ids.map(id => { const x = exerciseHistory(S, id, { limit: 100 }); const b = best1RM(S, id); return [id, {
      best: H.bestWeightFor(S, id), last: H.lastEntryFor(S, id)?.sets || null, e1rm: b ? { est: b.est, w: b.w, r: b.r, d: b.d } : null,
      metric: x.metric, record: x.best, values: x.points.map(p => p.y), volumes: x.sessions.map(s => s.volume), helped: isAssisted(id) }] })),
    volumes: S.workouts.map(w => H.workoutVolume(w)),
    fatigue: fatigueOf(S.workouts, NOW, opts), strength: strengthOf(S.workouts, NOW), load: loadOfWorkouts(S.workouts),
    rows: strengthExerciseRows(S, NOW).map(r => ({ id: r.id, est: r.est, current: r.current })),
    effort: (({ done, rated, hard, avg }) => ({ done, rated, hard, avg }))(effortSummary(S, 0)),
    home: { kind: h.kind, routines: h.routines.map(r => r.id), exercises: h.exercises, minutes: h.minutes, next: h.next?.iso || null, moved: !!h.moved, skipped: !!h.skipped }, week: weekProgress(S, TODAY),
    converted: convertStateUnit(S, S.unit === 'kg' ? 'lb' : 'kg'),
    flow: { entries: running, units, steps: running.map((_, n) => ({ superset: supersetFlowStep(running, H.unitOf(units, n), n), next: nextUnfinishedUnit(running, units, n), rest: restSecFor(running, H.unitOf(units, n), 90) })) }
  } }
})

const plans = Array.from({ length: 400 }, () => {
  const p = { goals: some(GOALS, int(0, 3)), experience: pick(LEVELS), environment: pick(PLACES), daysPerWeek: int(1, 6), duration: pick(DURATIONS), limits: some(LIMITS, pick([0, 0, 1, 2])), avoidEx: some(poolIds(), pick([0, 0, 3])), preferEx: some(poolIds(), pick([0, 0, 2])).concat(chance(0.1) ? [pick(CATALOGUE).id] : []), planVariant: pick([0, 0, 1, 2, 7]) }
  if (chance(0.7)) p.equipment = some(Object.keys(KIT), int(0, 8))
  if (chance(0.5)) p.weekdays = some([0, 1, 2, 3, 4, 5, 6], p.daysPerWeek)
  const weekStart = chance(0.5) ? 1 : 0, r = buildPlan(p, { weekStart })
  if (r.ok) { const s = { routines: [], week: {} }; applyPlan(s, r.plan); delete r.plan.id }
  return { p, weekStart, r }
})
const out = new URL('../BarbellCore/Tests/BarbellCoreTests/Fixtures/golden.json', import.meta.url)
writeFileSync(out, JSON.stringify({ today: TODAY, now: NOW, states, plans }))
console.log(states.length, 'states', states.reduce((n, s) => n + s.S.workouts.length, 0), 'workouts', plans.length, 'plans', plans.filter(p => !p.r.ok).length, 'refused')
