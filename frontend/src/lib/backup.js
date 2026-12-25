// Reading a backup file back in. An import replaces the whole profile, and the screens walk its
// lists without asking (`S.workouts.map`), so a file with the wrong shape in one field used to
// leave an app that crashed on every start. Everything that decides whether a file may replace
// the profile is here, before anything is replaced.

const record = x => !!x && typeof x === 'object' && !Array.isArray(x)
const clone = o => JSON.parse(JSON.stringify(o))
const bad = why => new Error('not a Barbell backup (' + why + ')')

// A list of records. Entries that are not objects carry nothing to restore and are dropped, the
// same reading PUT /api/data has; something that is not a list at all is refused.
function records(v, name) {
  if (v == null) return []
  if (!Array.isArray(v)) throw bad(name + ' is not a list')
  return v.filter(record)
}

const entries = (v, name) => records(v, name).map(e => ({ ...e, sets: records(e.sets, name + '.sets') }))

/**
 * The profile a backup file holds, laid over the defaults `def` — or a throw that says what is
 * wrong with the file. Never a half-usable profile: a field is the type its default has, or the
 * file is refused (lists and maps, which hold data) or the default used (single settings).
 */
export function readBackup(text, def) {
  let data
  try { data = JSON.parse(text) } catch { throw bad('not valid JSON') }
  if (!record(data)) throw bad('no profile in it')
  if (!data.workouts) throw bad('no workouts')
  if (!data.routines) throw bad('no routines')

  const out = { ...clone(def), ...data }
  for (const [k, d] of Object.entries(def)) {
    const v = data[k]
    if (d === null) continue                       // no type to hold it to
    if (v == null) out[k] = clone(d)
    else if (Array.isArray(d)) { if (!Array.isArray(v)) throw bad(k + ' is not a list') }
    else if (typeof d === 'object') { if (!record(v)) throw bad(k + ' is not an object') }
    else if (typeof v !== typeof d) out[k] = d
  }

  out.workouts = records(data.workouts, 'workouts').map(w => ({ ...w, entries: entries(w.entries, 'workouts.entries') }))
  if (out.workouts.some(w => typeof w.d !== 'string')) throw bad('a workout has no date')
  out.routines = records(data.routines, 'routines').map(r => ({ ...r, ex: records(r.ex, 'routines.ex') }))
  for (const k of ['bodyweight', 'customEx', 'equipProfiles', 'gymCards']) out[k] = records(data[k], k)
  if (out.bodyweight.some(b => typeof b.d !== 'string')) throw bad('a weigh-in has no date')

  // The session that was running when the file was written. Not worth refusing a history over.
  out.active = record(data.active) && Array.isArray(data.active.entries)
    ? { ...data.active, entries: entries(data.active.entries, 'active.entries') } : null

  if (data.coach != null) {
    if (!record(data.coach)) throw bad('coach is not an object')
    out.coach = { ...data.coach }
    for (const k of ['log', 'chat']) if (k in out.coach) out.coach[k] = records(out.coach[k], 'coach.' + k)
  }
  return out
}
