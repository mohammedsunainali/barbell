// First-run flow as data: which step comes next, where an interrupted run resumes, and the one
// function that turns an accepted plan into saved training. The screens are in
// views/MobileOnboarding.jsx; nothing here needs a browser.
import { applyPlan, planSaved, libraryEquipment, DEFAULT_DAYS, GOALS, LEVELS, PLACES, DURATIONS } from './plan-builder.js'

export const ONBOARDING_VERSION = 4
export const NAME_MAX = 40

// Questions, in order. `ready` is not here: once the plan is saved the flow is complete, and
// "Ready" is only what the app shows until the person taps through.
export const STEPS = ['welcome', 'name', 'goals', 'experience', 'place', 'equipment', 'days', 'minutes', 'body', 'prefs', 'schedule', 'plan']
// Building a new plan later asks only what the plan depends on.
export const REBUILD_STEPS = ['goals', 'experience', 'place', 'equipment', 'days', 'minutes', 'prefs', 'schedule', 'plan']
export const OPTIONAL = new Set(['name', 'body', 'prefs'])

export const nextStep = (step, steps = STEPS) => steps[Math.min(steps.length - 1, steps.indexOf(step) + 1)]
export const prevStep = (step, steps = STEPS) => steps[Math.max(0, steps.indexOf(step) - 1)]
/** Position among the questions, for the progress line. Welcome is not a question. */
export function progressOf(step, steps = STEPS) {
  const asked = steps.filter(s => s !== 'welcome')
  return { position: Math.max(1, asked.indexOf(step) + 1), total: asked.length }
}

/**
 * The step to open on. Older versions stored a number: 1 splash, 2 welcome, 3 name, 4 goal,
 * 5 the timed "Preparing" screen that never made a plan. Their answers are kept and the run
 * continues at the first question they did not have.
 */
export function resumeStep(ob) {
  if (!ob || ob.complete) return 'welcome'
  if (ob.version === ONBOARDING_VERSION) return STEPS.includes(ob.step) ? ob.step : 'welcome'
  if (!ob.legal) return 'welcome'
  const n = Number(ob.step) || 0
  return n >= 5 ? 'experience' : n === 4 ? 'goals' : 'name'
}
/** Whether boot should show the flow: never to someone who finished, or who has training here. */
export const needsOnboarding = (ob, hasData) => !ob?.complete && (!hasData || !!ob?.legal || !!ob?.startedAt)

export const cleanName = v => [...String(v || '').normalize('NFC').replace(/[\p{Cc}\u202A-\u202E\u2066-\u2069]/gu, ' ').replace(/\s+/g, ' ').trim()].slice(0, NAME_MAX).join('').trim()

/** Whether the answer on a step is enough to go on. Optional steps always are. */
export function answered(step, p = {}) {
  switch (step) {
    case 'goals': return (p.goals || []).some(g => GOALS.includes(g))
    case 'experience': return LEVELS.includes(p.experience)
    case 'place': return PLACES.includes(p.environment)
    case 'equipment': return Array.isArray(p.equipment)
    case 'days': return p.daysPerWeek >= 1 && p.daysPerWeek <= 6
    case 'minutes': return DURATIONS.includes(p.duration)
    case 'schedule': return (p.weekdays || []).length === p.daysPerWeek
    default: return true
  }
}

/** Tap a goal: add it as the next priority, or remove it and close the gap. Three at most. */
export function toggleGoal(goals, goal, max = 3) {
  const list = (goals || []).filter(g => GOALS.includes(g))
  return list.includes(goal) ? list.filter(g => g !== goal) : list.length >= max ? list : [...list, goal]
}
/** A new number of days gets a sensible spread; the same number keeps the days already chosen. */
export const withDays = (p, n) => ({ ...p, daysPerWeek: n, weekdays: (p.weekdays || []).length === n ? p.weekdays : DEFAULT_DAYS[n] })

export const EQUIP_PROFILE_ID = 'eq-plan'
/** The kit from the questions becomes the library's equipment profile, so both agree. */
export function applyEquipment(s, p) {
  const profile = { id: EQUIP_PROFILE_ID, name: p.environment || 'My equipment', equipment: libraryEquipment(p.equipment) }
  s.equipProfiles = [...(s.equipProfiles || []).filter(x => x.id !== EQUIP_PROFILE_ID), profile]
  if (!s.activeEquipId || s.activeEquipId === EQUIP_PROFILE_ID) {
    s.activeEquipId = EQUIP_PROFILE_ID
    s.equipFilterOn = p.environment !== 'Gym'
  }
}

/**
 * Save an accepted plan and prove it: write, make it durable, read the durable copy back, and
 * only then mark the flow finished. Throws with nothing marked complete when any part fails; a
 * retry is safe because applyPlan recognises its own work.
 *
 * `store` is { get, update }; `durable` is { save, load } on a phone, or null in a browser.
 */
export async function savePlan({ store, durable, plan, answers, replaceWeek = false, finish = null }) {
  let kept = []
  store.update(s => {
    kept = applyPlan(s, plan, { replaceWeek }).kept
    s.personalization = { ...s.personalization, ...answers }
    applyEquipment(s, s.personalization)
  })
  if (!planSaved(store.get(), plan, kept)) throw new Error('The plan was not saved.')
  if (durable) {
    await durable.save(store.get())
    const back = await durable.load()
    if (!back || !planSaved(back, plan, kept)) throw new Error('The plan could not be written to this iPhone. Check that it has free storage.')
  }
  if (finish) store.update(finish)
  return { kept }
}
export const finished = mode => s => {
  s.onboarding = { ...s.onboarding, version: ONBOARDING_VERSION, step: 'plan', complete: true, mode, finishedAt: Date.now() }
}
