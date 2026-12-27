// What Home should offer right now. One answer, decided here, so the headline, the card and the
// button can never disagree. Pure: `iso` is today.
import { effectiveRoutines, nextTrainingDay } from './history.js'
import { estimateMinutes } from './plan-builder.js'
import { weekKey, weekStartOf } from './format.js'

export const minutesOf = (routines, rest) => routines.reduce((n, r) => n + ((r.ex || []).length ? estimateMinutes(r.ex, rest) : 0), 0)

/**
 * kind:
 *   active      a workout is open
 *   planned     something on today's plan is still to do (`doneToday` may already hold another)
 *   empty       today's routine exists but has no exercises yet
 *   done        today's training is logged and nothing planned is left
 *   rest        nothing today; `skipped` when a planned day was set to rest
 *   unscheduled there are routines, but none on any day
 *   none        no routines at all
 */
export function homeState(S, iso) {
  const planned = effectiveRoutines(S, iso)
  const logged = (S.workouts || []).filter(w => w.d === iso)
  const covered = new Set(logged.flatMap(w => w.routineIds || [w.routineId]).filter(Boolean))
  // A session with no routine on it (freestyle, or logged by an old version) counts as the day's
  // training: Home does not ask again for something the person has decided they did.
  const left = logged.length && !planned.some(r => covered.has(r.id)) ? [] : planned.filter(r => !covered.has(r.id))
  const todo = left.filter(r => (r.ex || []).length)
  const base = {
    routines: todo, exercises: todo.reduce((n, r) => n + r.ex.length, 0), minutes: minutesOf(todo, S.restSec),
    doneToday: logged.at(-1) || null, next: nextTrainingDay(S, iso),
    moved: S.dayPlan?.[iso] !== undefined && S.dayPlan[iso] !== 'rest' && todo.length > 0
  }
  if (S.active) return { ...base, kind: 'active' }
  if (todo.length) return { ...base, kind: 'planned' }
  if (logged.length) return { ...base, kind: 'done' }
  if (left.length) return { ...base, kind: 'empty', routines: left }
  if (!S.routines.length) return { ...base, kind: 'none' }
  const wd = new Date(iso + 'T12:00:00').getDay()
  const skipped = S.dayPlan?.[iso] === 'rest' && [].concat(S.week?.[wd] || []).length > 0
  return { ...base, kind: base.next || skipped ? 'rest' : 'unscheduled', skipped }
}

/** Days trained and days planned this week, by day: two sessions on one day are one day. */
export function weekProgress(S, iso) {
  const ws = weekStartOf(S), wk = weekKey(iso, ws)
  return {
    done: new Set((S.workouts || []).filter(w => weekKey(w.d, ws) === wk).map(w => w.d)).size,
    planned: Object.values(S.week || {}).filter(ids => [].concat(ids || []).some(id => S.routines.some(r => r.id === id && (r.ex || []).length))).length
  }
}
