// The plan generator: answers in, a real week of training out. Pure, deterministic and entirely
// on the phone — the same answers always give the same plan, and every choice it makes can be
// said in a sentence (`reasons`). It is a set of rules, not AI, and must not be described as AI.
//
// What it will not do, on purpose:
//   · guess a weight. Every load starts at 0 and the person picks the first one; from there the
//     normal progression rules (progression.js) take over.
//   · promise a result, or treat a movement limitation as a diagnosis. A limitation only keeps
//     the exercises that load that area hardest out of the plan.
//   · touch saved data. buildPlan() returns a proposal; applyPlan() is the only writer.
import { EXIDX } from './exercises.js'
import { MONDAY, weekDayOffset } from './format.js'

export const GOALS = ['Strength & Conditioning', 'Bodybuilding', 'Fat Loss', 'Muscle Gain', 'Stamina & Mobility', 'General Fitness']
export const MAX_GOALS = 3
export const LEVELS = ['Beginner', 'Intermediate', 'Advanced']
export const PLACES = ['Gym', 'Home', 'Outdoors', 'A mix of places']
export const DURATIONS = [15, 20, 30, 45, 60, 90]
export const LIMITS = ['knees', 'lower back', 'shoulders', 'wrists', 'impact']

/* ---------- equipment ---------- */

// What a person says they own → the library's equipment tags it unlocks. `bar`, `bench` and
// `bars` have no tag of their own (the library files a pull-up under "body weight"), so they
// only gate the exercises below.
export const KIT = {
  dumbbell: ['dumbbell'],
  barbell: ['barbell', 'olympic barbell'],
  bench: [],
  bar: [],
  cable: ['cable'],
  machine: ['leverage machine', 'sled machine', 'smith machine', 'assisted'],
  kettlebell: ['kettlebell'],
  band: ['band', 'resistance band'],
  cardio: ['stationary bike', 'elliptical machine', 'stepmill machine', 'skierg machine']
}
export const KIT_FOR_PLACE = {
  Gym: ['dumbbell', 'barbell', 'bench', 'bar', 'cable', 'machine', 'kettlebell', 'cardio'],
  Home: [], Outdoors: [], 'A mix of places': []
}
export const libraryEquipment = kit => ['body weight', ...new Set((kit || []).flatMap(k => KIT[k] || []))]

/* ---------- the exercises it may choose from ---------- */

// [id, kit needed, lowest level (0–2), what it loads hard, extra]
// Order is preference. Every id is checked against the library by a test.
const K = 'knees', B = 'lower back', S = 'shoulders', W = 'wrists', I = 'impact'
const POOL = {
  squat: [
    ['0043', ['barbell'], 1, [K, B]], ['0739', ['machine'], 0, [K]], ['0743', ['machine'], 1, [K]],
    ['1760', ['dumbbell'], 0, [K]], ['0534', ['kettlebell'], 0, [K]], ['1004', ['band'], 0, [K]], ['1685', [], 0, [K]]],
  hinge: [
    ['0085', ['barbell'], 1, [B]], ['0032', ['barbell'], 2, [B]], ['1459', ['dumbbell'], 0, [B]],
    ['0549', ['kettlebell'], 1, [B]], ['1409', ['barbell'], 1, []], ['1009', ['band'], 0, [B]], ['3013', [], 0, []], ['3561', [], 0, []]],
  lunge: [
    ['0381', ['dumbbell'], 0, [K], { side: true }], ['0410', ['dumbbell', 'bench'], 1, [K], { side: true }],
    ['1001', ['band'], 0, [K], { side: true }], ['2368', [], 0, [K], { side: true }], ['1460', [], 1, [K], { side: true }]],
  chest: [
    ['0025', ['barbell', 'bench'], 1, [S]], ['0289', ['dumbbell', 'bench'], 0, [S]], ['0577', ['machine'], 0, []],
    ['0047', ['barbell', 'bench'], 1, [S]], ['0314', ['dumbbell', 'bench'], 0, [S]], ['2144', ['cable'], 0, []],
    ['1254', ['band', 'bench'], 0, []], ['0662', [], 1, [W]], ['0493', [], 0, [W]], ['0659', [], 0, []]],
  press: [
    ['0426', ['dumbbell'], 0, [S]], ['0603', ['machine'], 0, [S]], ['0553', ['kettlebell'], 1, [S]],
    ['0219', ['cable'], 0, [S]], ['0997', ['band'], 0, [S]], ['3662', [], 1, [S, W]]],
  row: [
    ['0027', ['barbell'], 1, [B]], ['0861', ['cable'], 0, []], ['1350', ['machine'], 0, []],
    ['0292', ['dumbbell', 'bench'], 0, [], { side: true }], ['0293', ['dumbbell'], 0, [B]],
    ['0541', ['kettlebell'], 0, [B], { side: true }], ['3144', ['band'], 0, []], ['0499', ['bar'], 0, []], ['3165', [], 0, []]],
  pull: [
    ['2330', ['cable'], 0, []], ['0652', ['bar'], 2, []], ['1326', ['bar'], 1, []], ['0017', ['machine'], 0, []],
    ['0974', ['band'], 0, []], ['1013', ['band'], 0, []]],
  quads: [['0585', ['machine'], 0, [K]], ['3007', ['band'], 0, [K]]],
  hams: [['0586', ['machine'], 0, []], ['0599', ['machine'], 0, []]],
  calves: [['0605', ['machine'], 0, []], ['0417', ['dumbbell'], 0, []], ['1373', [], 0, []]],
  side: [['0334', ['dumbbell'], 0, [S]], ['0178', ['cable'], 0, [S]], ['0977', ['band'], 0, [S]]],
  rear: [['0203', ['cable'], 0, []], ['0380', ['dumbbell'], 0, []], ['0993', ['band'], 0, []]],
  biceps: [
    ['0294', ['dumbbell'], 0, []], ['0031', ['barbell'], 0, []], ['0868', ['cable'], 0, []],
    ['0313', ['dumbbell'], 0, []], ['0968', ['band'], 0, []]],
  triceps: [
    ['0241', ['cable'], 0, []], ['0430', ['dumbbell'], 0, [S]], ['0998', ['band'], 0, []],
    ['0129', ['bench'], 0, [S, W]], ['0815', [], 0, [S, W]]],
  core: [
    ['0276', [], 0, []], ['0979', ['band'], 0, []], ['0274', [], 0, [B]], ['0472', ['bar'], 1, [S]],
    ['3544', [], 0, [S], { sec: 30 }], ['0464', [], 1, [S, W]]],
  engine: [
    ['3666', ['cardio'], 0, [], { cardio: true, speed: 5 }], ['2141', ['cardio'], 0, [], { cardio: true, speed: 6 }],
    ['0630', [], 1, [W], { sec: 30 }], ['3361', [], 1, [K, I], { sec: 30 }], ['1160', [], 1, [K, W, I], { sec: 30 }],
    ['1685', [], 0, [K], { sec: 40 }], ['3561', [], 0, [], { sec: 40 }]],
  mobility: [
    ['1604', [], 0, [K], { sec: 40 }], ['1346', [], 0, [K], { sec: 30 }], ['1511', [], 0, [], { sec: 30 }],
    ['1494', [], 0, [], { sec: 40 }], ['0794', [], 0, [], { sec: 30 }], ['1424', [], 0, [], { sec: 30 }], ['1363', [], 0, [], { sec: 30 }]]
}
// When an area is off limits or the kit has nothing for a slot, train something that is still open.
const FALLBACK = { squat: 'hinge', lunge: 'hinge', quads: 'calves', hams: 'hinge', press: 'chest', side: 'rear', pull: 'row', rear: 'row', biceps: 'row', triceps: 'chest', chest: 'triceps', engine: 'mobility' }
const MAIN = new Set(['squat', 'hinge', 'lunge', 'chest', 'press', 'row', 'pull'])

export const poolIds = () => [...new Set(Object.values(POOL).flat().map(([id]) => id))]

// A favourite from outside the pool joins the slot its main muscle belongs to.
const SLOT_OF_MUSCLE = {
  quads: 'squat', glutes: 'hinge', hamstrings: 'hams', pectorals: 'chest', delts: 'side', lats: 'pull',
  'upper back': 'row', calves: 'calves', biceps: 'biceps', triceps: 'triceps', abs: 'core', 'cardiovascular system': 'engine'
}

/* ---------- the shape of a week ---------- */

const T = {
  fullA: ['Full Body A', 'figureStrength', ['squat', 'chest', 'row', 'hams', 'core', 'side', 'biceps', 'calves', 'triceps', 'rear']],
  fullB: ['Full Body B', 'figureStrength', ['hinge', 'press', 'pull', 'lunge', 'core', 'triceps', 'rear', 'calves', 'biceps', 'side']],
  fullC: ['Full Body C', 'figureStrength', ['lunge', 'chest', 'row', 'press', 'core', 'biceps', 'triceps', 'calves', 'rear', 'side']],
  upperA: ['Upper A', 'barbell', ['chest', 'row', 'press', 'pull', 'side', 'triceps', 'biceps', 'core']],
  lowerA: ['Lower A', 'legs', ['squat', 'hinge', 'quads', 'hams', 'calves', 'core', 'lunge']],
  upperB: ['Upper B', 'barbell', ['press', 'pull', 'chest', 'row', 'rear', 'biceps', 'triceps', 'core']],
  lowerB: ['Lower B', 'legs', ['hinge', 'lunge', 'hams', 'quads', 'calves', 'core', 'squat']],
  push: ['Push', 'barbell', ['chest', 'press', 'chest', 'side', 'triceps', 'core', 'chest', 'triceps', 'side']],
  pullDay: ['Pull', 'pullup', ['pull', 'row', 'rear', 'biceps', 'row', 'core', 'pull', 'biceps', 'rear']],
  legs: ['Legs', 'legs', ['squat', 'hinge', 'lunge', 'hams', 'calves', 'core', 'quads', 'calves', 'squat']],
  pushB: ['Push B', 'barbell', ['press', 'chest', 'side', 'triceps', 'chest', 'core', 'press', 'triceps', 'chest']],
  pullB: ['Pull B', 'pullup', ['row', 'pull', 'biceps', 'rear', 'pull', 'core', 'row', 'biceps', 'rear']],
  legsB: ['Legs B', 'legs', ['hinge', 'squat', 'quads', 'hams', 'calves', 'core', 'lunge', 'calves', 'hams']],
  engine: ['Stamina', 'figureRun', ['engine', 'engine', 'core', 'engine', 'mobility', 'mobility']],
  mobility: ['Mobility & Core', 'stretch', ['mobility', 'core', 'mobility', 'mobility', 'core', 'mobility']]
}
// Splitting the body over several days only works with enough different movements to fill each day.
// Without weights there is one honest pulling exercise, so those weeks stay full-body.
const canSplit = kit => ['dumbbell', 'barbell', 'cable', 'machine', 'kettlebell', 'band'].some(k => kit.includes(k))
function weekShape(days, level, goal, kit) {
  if (goal === 'Stamina & Mobility') {
    return [['fullA'], ['fullA', 'engine'], ['fullA', 'engine', 'fullB'], ['fullA', 'engine', 'fullB', 'mobility'],
      ['fullA', 'engine', 'fullB', 'mobility', 'fullC'], ['fullA', 'engine', 'fullB', 'mobility', 'fullC', 'engine']][days - 1]
  }
  if (days <= 3) return [['fullA'], ['fullA', 'fullB'], ['fullA', 'fullB', 'fullC']][days - 1]
  if (!canSplit(kit)) return ['fullA', 'fullB', 'engine', 'fullC', 'mobility', 'engine'].slice(0, days)
  if (days === 4) return ['upperA', 'lowerA', 'upperB', 'lowerB']
  // Beginners get at most four hard days; the rest of the week stays easy.
  if (level === 0) return days === 5 ? ['upperA', 'lowerA', 'mobility', 'upperB', 'lowerB'] : ['upperA', 'lowerA', 'mobility', 'upperB', 'lowerB', 'engine']
  if (days === 5) return ['push', 'pullDay', 'legs', 'upperB', 'lowerB']
  return ['push', 'pullDay', 'legs', 'pushB', 'pullB', 'legsB']
}
export const DEFAULT_DAYS = { 1: [1], 2: [1, 4], 3: [1, 3, 5], 4: [1, 2, 4, 5], 5: [1, 2, 3, 5, 6], 6: [1, 2, 3, 4, 5, 6] }

/* ---------- sets, reps, rest ---------- */

// [main reps low–high, accessory low–high, main rest, accessory rest]
const SCHEME = {
  'Strength & Conditioning': [5, 6, 8, 10, 150, 75],
  Bodybuilding: [6, 8, 10, 12, 120, 75],
  'Muscle Gain': [6, 8, 10, 12, 120, 75],
  'Fat Loss': [8, 10, 12, 15, 75, 45],
  'Stamina & Mobility': [12, 15, 12, 15, 60, 45],
  'General Fitness': [8, 10, 10, 12, 90, 60]
}
const SETUP_SEC = 60, WARMUP_SEC = 180, SEC_PER_REP = 3.5

/** Seconds one planned exercise takes: the sets, the rest between them and getting set up. */
export function exerciseSeconds(e, defaultRest = 90) {
  const mode = e.mode || 'reps'
  if (mode === 'cardio' || e.min != null) return (e.min || 20) * 60 * (e.sets || 1) + SETUP_SEC
  const sets = e.sets || 3
  const work = mode === 'time' ? e.sec || 45 : (e.reps || 10) * SEC_PER_REP
  return Math.round(sets * work + (sets - 1) * (e.restSec || defaultRest) + SETUP_SEC)
}
/** Whole minutes for a routine, warm-up included. The number shown everywhere a plan is listed. */
export const estimateMinutes = (ex, defaultRest) =>
  (ex || []).length ? Math.round((WARMUP_SEC + ex.reduce((n, e) => n + exerciseSeconds(e, defaultRest), 0)) / 60) : 0

/* ---------- input ---------- */

const oneOf = (list, v, fallback) => (list.includes(v) ? v : fallback)
/** Everything the generator reads, with a safe value for whatever was skipped or damaged. */
export function planInput(p = {}) {
  const days = Math.min(6, Math.max(1, Math.round(Number(p.daysPerWeek)) || 3))
  const place = oneOf(PLACES, p.environment, 'Home')
  const kit = [...new Set((Array.isArray(p.equipment) ? p.equipment : KIT_FOR_PLACE[place]).filter(k => KIT[k]))]
  const picked = [...new Set((Array.isArray(p.weekdays) ? p.weekdays : []).filter(d => Number.isInteger(d) && d >= 0 && d <= 6))]
  const ids = v => (Array.isArray(v) ? v : []).filter(id => EXIDX[id])
  return {
    goals: (Array.isArray(p.goals) ? p.goals : []).filter(g => GOALS.includes(g)).slice(0, MAX_GOALS),
    level: Math.max(0, LEVELS.indexOf(p.experience)),
    place, kit, days,
    weekdays: picked.length === days ? picked : DEFAULT_DAYS[days],
    minutes: oneOf(DURATIONS, p.duration, 45),
    limits: (Array.isArray(p.limits) ? p.limits : []).filter(l => LIMITS.includes(l)),
    avoid: ids(p.avoidEx), prefer: ids(p.preferEx),
    variant: Math.max(0, Math.round(Number(p.planVariant)) || 0)
  }
}

/* ---------- building ---------- */

function candidates(slot, q, used) {
  const fits = ([id, kit, level, loads], cap) =>
    kit.every(k => q.kit.includes(k)) && level <= cap && !loads.some(l => q.limits.includes(l)) && !q.avoid.includes(id)
  const own = libraryEquipment(q.kit)
  const liked = q.prefer
    .filter(id => !q.avoid.includes(id) && own.includes(EXIDX[id].eq))
    .map(id => {
      const [known, row] = Object.entries(POOL).map(([s, rows]) => [s, rows.find(r => r[0] === id)]).find(([, r]) => r) || []
      if (row) return known === slot && fits(row, 2) ? row : null
      return SLOT_OF_MUSCLE[EXIDX[id].tg] === slot ? [id, [], 0, []] : null
    }).filter(Boolean)
  let open = POOL[slot].filter(r => fits(r, q.level))
  // Something at your level comes first; a harder version is still better than a missing movement
  // only for people past the beginner stage.
  if (!open.length && q.level > 0) open = POOL[slot].filter(r => fits(r, 2))
  const turn = open.length ? q.variant % open.length : 0
  const rows = [...liked, ...open.slice(turn), ...open.slice(0, turn)].filter((r, i, a) => a.findIndex(x => x[0] === r[0]) === i)
  return rows.sort((a, b) => (used.get(a[0]) || 0) - (used.get(b[0]) || 0))   // stable: least used this week first
}

function configFor(row, main, q) {
  const [id, , , , x = {}] = row
  const [lo, hi, aLo, aHi, rest, aRest] = SCHEME[q.goals[0] || 'General Fitness']
  if (x.cardio) return { id, sets: 1, min: Math.max(5, Math.round(q.minutes / 4)), speed: x.speed, mode: 'cardio' }
  if (x.sec) return { id, sets: 2, sec: x.sec + q.level * 5, weight: 0, mode: 'time', restSec: 30, bodyweight: true }
  const bodyweight = EXIDX[id].eq === 'body weight'
  // Beginners practise lighter with a few more reps; nobody maxes out a movement they just met.
  let bottom = main ? lo : aLo, top = main ? hi : aHi
  if (q.level === 0) { bottom = Math.max(8, bottom); top = Math.max(10, top) }
  // No load to add, so the range is wide enough to grow into.
  if (bodyweight) [bottom, top] = [[8, 12], [10, 15], [12, 20]][q.level]
  const short = q.minutes <= 20   // little time goes to more exercises, not to long rests
  const per = x.side ? 2 : 1   // the app stores both sides together
  return {
    id, sets: main && q.level > 0 && !short ? 3 : 2, reps: top * per, repsMin: bottom * per, weight: 0, mode: 'reps',
    prog: 'double', restSec: Math.min(main ? rest : aRest, short ? 60 : Infinity), ...(bodyweight ? { bodyweight: true } : {}), ...(x.side ? { side: true } : {})
  }
}

function buildSession(key, q, used) {
  const [name, emoji, slots] = T[key]
  const ex = [], taken = new Set()
  const limit = q.minutes
  const lastUsed = new Set()
  const pick = slot => {
    for (let s = slot, hops = 0; s && hops < 4; s = FALLBACK[s], hops++) {
      const row = candidates(s, q, used).find(r => !taken.has(r[0]))
      if (row) return [row, MAIN.has(s)]
    }
    return null
  }
  // A finisher for people whose list includes conditioning, when the day is a strength day.
  const wantsEngine = !['engine', 'mobility'].includes(key) && q.goals.some(g => g === 'Fat Loss' || g === 'Stamina & Mobility' || g === 'Strength & Conditioning')
  const order = wantsEngine ? [...slots.slice(0, 3), 'engine', ...slots.slice(3)] : slots
  order.forEach((slot, i) => {
    const got = pick(slot)
    if (!got) return
    const cfg = configFor(got[0], got[1] && i < 4, q)
    if (estimateMinutes([...ex, cfg]) > limit) return   // a shorter exercise further down may still fit
    ex.push(cfg); taken.add(cfg.id); lastUsed.add(cfg.id)
  })
  // Room left: another set for the first lifts before anything else.
  for (let round = 0; round < 2; round++) {
    ex.forEach((e, i) => {
      const cap = e.mode === 'reps' ? (i < 3 ? 3 + (q.level === 2 ? 1 : 0) : 3) : e.mode === 'time' ? 3 : 1
      if (e.sets >= cap) return
      e.sets++
      if (estimateMinutes(ex) > limit) e.sets--
    })
  }
  // Conditioning goes last, when it cannot cost the lifts anything.
  if (wantsEngine) {
    const engineIds = POOL.engine.map(r => r[0])
    ex.sort((a, b) => Number(a.mode !== 'reps' && engineIds.includes(a.id)) - Number(b.mode !== 'reps' && engineIds.includes(b.id)))
  }
  lastUsed.forEach(id => used.set(id, (used.get(id) || 0) + 1))
  return { key, name, emoji, minutes: estimateMinutes(ex), ex }
}

// Small stable hash (FNV-1a) so a plan can be recognised as the same plan.
const hash = v => {
  let h = 0x811c9dc5
  for (const c of JSON.stringify(v)) { h ^= c.codePointAt(0); h = Math.imul(h, 0x01000193) }
  return (h >>> 0).toString(36)
}

const SPLIT_REASON = {
  full: 'Full-body sessions, so each muscle is trained more than once a week.',
  upperLower: 'Upper and lower body alternate, so one half recovers while the other works.',
  ppl: 'Push, pull and leg days, so each muscle has time to recover before its next session.',
  mixed: 'Strength days alternate with stamina and mobility days.'
}

/**
 * Build a week from the onboarding answers.
 * → { ok: true, plan: { id, sessions, schedule, reasons } } or { ok: false, error }.
 */
export function buildPlan(profile, { weekStart = MONDAY } = {}) {
  const q = planInput(profile)
  const shape = weekShape(q.days, q.level, q.goals[0], q.kit)
  const used = new Map()
  const seen = {}
  const sessions = shape.map(k => {
    const s = buildSession(k, q, used)
    seen[k] = (seen[k] || 0) + 1
    return seen[k] > 1 ? { ...s, key: k + seen[k], name: `${s.name} ${seen[k]}` } : s
  })
  if (sessions.some(s => s.ex.length < 2)) {
    return { ok: false, error: 'There are not enough exercises left with these choices. Allow more equipment, a longer session or fewer exclusions.' }
  }
  const days = [...q.weekdays].sort((a, b) => weekDayOffset(a, weekStart) - weekDayOffset(b, weekStart))
  const schedule = sessions.map((s, i) => ({ day: days[i], key: s.key }))

  const goal = q.goals[0] || 'General Fitness'
  const main = sessions[0].ex.find(e => e.mode === 'reps')
  const per = main?.side ? 2 : 1
  const range = main ? `${main.repsMin / per}–${main.reps / per}` : ''
  const split = shape.includes('engine') && shape.includes('fullA') ? 'mixed' : shape.includes('push') ? 'ppl' : shape.includes('upperA') ? 'upperLower' : 'full'
  const reasons = [SPLIT_REASON[split]]
  if (main) reasons.push(q.level === 0
    ? `Most sets start at ${range} reps, so you can learn each movement at an effort you control.`
    : `The first exercises use ${range} reps, to match ${goal.toLowerCase()}.`)
  reasons.push(`Each session is planned to fit in ${q.minutes} minutes, rest included.`)
  if (q.days < 7) reasons.push(`${7 - q.days} rest ${7 - q.days === 1 ? 'day' : 'days'} a week for recovery.`)
  if (q.limits.length) reasons.push(`Exercises that load the ${q.limits.map(l => (l === 'impact' ? 'joints with jumping' : l)).join(', ')} hardest are left out. This is not medical advice.`)
  reasons.push('Weights start empty. Pick a load you can lift with good form, and Barbell suggests the next one from what you log.')

  const body = { sessions, schedule }
  return { ok: true, plan: { id: 'p' + hash([q, body]), variant: q.variant, minutes: Math.max(...sessions.map(s => s.minutes)), ...body, reasons } }
}

/* ---------- saving ---------- */

/** Everything that must be true before a plan may be saved. Returns the first problem, or null. */
export function planProblem(plan) {
  if (!plan || !Array.isArray(plan.sessions) || !plan.sessions.length || !Array.isArray(plan.schedule)) return 'The plan is empty.'
  const keys = new Set(plan.sessions.map(s => s.key))
  if (keys.size !== plan.sessions.length) return 'Two sessions share a key.'
  for (const s of plan.sessions) {
    if (!s.name || !Array.isArray(s.ex) || !s.ex.length) return 'A session has no exercises.'
    if (new Set(s.ex.map(e => e.id)).size !== s.ex.length) return 'A session repeats an exercise.'
    for (const e of s.ex) {
      if (!EXIDX[e.id]) return `Unknown exercise ${e.id}.`
      if (!(e.sets >= 1) || !((e.reps || e.sec || e.min) > 0)) return `Exercise ${e.id} has no sets or reps.`
    }
  }
  if (plan.schedule.some(x => !keys.has(x.key) || !(x.day >= 0 && x.day <= 6))) return 'A day points at a missing session.'
  if (new Set(plan.schedule.map(x => x.day)).size !== plan.schedule.length) return 'Two sessions share a day.'
  return null
}

const routineId = (plan, key) => `g-${plan.id}-${key}`

/**
 * Write a plan into a draft state (call inside store.update). Safe to run twice: routine ids are
 * derived from the plan, so a retry finds its own work and changes nothing.
 *
 * Days that already hold a routine are kept unless `replaceWeek` — which the caller may only pass
 * after asking. Routines that exist are never edited or removed.
 */
export function applyPlan(s, plan, { replaceWeek = false } = {}) {
  const problem = planProblem(plan)
  if (problem) throw new Error(problem)
  s.routines = Array.isArray(s.routines) ? s.routines : []
  s.week = s.week && typeof s.week === 'object' ? s.week : {}
  const have = new Set(s.routines.map(r => r.id))
  let added = 0
  plan.sessions.forEach(x => {
    const id = routineId(plan, x.key)
    if (have.has(id)) return
    s.routines.push({ id, name: x.name, emoji: x.emoji, gen: plan.id, ex: x.ex.map(e => ({ ...e })) })
    added++
  })
  const mine = new Set(plan.sessions.map(x => routineId(plan, x.key)))
  if (replaceWeek) s.week = {}
  const kept = []
  plan.schedule.forEach(({ day, key }) => {
    const there = [].concat(s.week[day] || []).filter(id => have.has(id) || mine.has(id))
    if (there.some(id => !mine.has(id))) { kept.push(day); return }
    s.week[day] = [routineId(plan, key)]
  })
  return { added, kept }
}

/** Read the plan back out of the state: true only when every routine and free day landed. */
export function planSaved(S, plan, kept = []) {
  const by = new Map((S?.routines || []).map(r => [r.id, r]))
  return plan.sessions.every(x => by.get(routineId(plan, x.key))?.ex?.length === x.ex.length) &&
    plan.schedule.every(({ day, key }) => kept.includes(day) || [].concat(S.week?.[day] || []).includes(routineId(plan, key)))
}
