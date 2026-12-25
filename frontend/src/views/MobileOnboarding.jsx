// First run, and "build a new plan" later. The questions feed lib/plan-builder.js, the preview
// shows exactly what it made, and accepting saves that plan through lib/onboarding.js — nothing on
// these screens is a pretend step.
import { useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useStore } from '../store/useStore.js'
import { exercisePicker, confirmSheet } from '../sheets.jsx'
import { useUI } from '../store/useUI.js'
import { MOBILE, nativeLoad, nativeSave } from '../lib/mobile.js'
import { LOCAL_ONLY } from '../lib/product.js'
import { DAYN, DAYS, todayISO, weekOrder, weekStartOf } from '../lib/format.js'
import { EXIDX } from '../lib/exercises.js'
import { exerciseNameFor } from '../lib/i18n.js'
import { exLine } from '../lib/history.js'
import { glyphOf } from '../lib/glyphs.js'
import { buildPlan, GOALS, LEVELS, PLACES, DURATIONS, KIT_FOR_PLACE, MAX_GOALS, DEFAULT_DAYS } from '../lib/plan-builder.js'
import {
  ONBOARDING_VERSION, NAME_MAX, OPTIONAL, REBUILD_STEPS, STEPS, answered, cleanName, finished,
  nextStep, prevStep, progressOf, resumeStep, savePlan, toggleGoal, withDays
} from '../lib/onboarding.js'
import { Button } from '../components/ui.jsx'
import Icon from '../components/Icon.jsx'
import { TermsReader, PrivacyReader } from './ServerConnect.jsx'
import { LocalPrivacy, LocalTerms } from './LegalLocal.jsx'
import '../onboarding.css'

const GOAL_ICON = ['barbell', 'arm', 'flame', 'figureStrength', 'stretch', 'heart']
const GOAL_SUB = ['Get stronger and fitter', 'Build size and shape', 'Keep muscle while losing fat', 'Add muscle overall', 'Last longer, move better', 'A bit of everything']
const LEVEL_SUB = ['New to training, or back after a long break', 'Training regularly for some months', 'Training for years, and confident with the big lifts']
const PLACE_ICON = ['machine', 'house', 'sun', 'shuffle']
const PLACE_SUB = ['Machines, racks and free weights', 'With whatever you have', 'Parks, tracks and open space', 'The plan uses what you can always reach']
const KITS = [
  ['dumbbell', 'Dumbbells', 'dumbbell'], ['barbell', 'Barbell and plates', 'barbell'], ['bench', 'Bench', 'list'], ['bar', 'Pull-up bar', 'pullup'],
  ['kettlebell', 'Kettlebell', 'kettlebell'], ['band', 'Resistance bands', 'link'], ['cable', 'Cable machine', 'plate'], ['machine', 'Weight machines', 'machine'], ['cardio', 'Cardio machines', 'bike']
]
const LIMIT_LABEL = [['knees', 'Knees'], ['lower back', 'Lower back'], ['shoulders', 'Shoulders'], ['wrists', 'Wrists'], ['impact', 'Jumping']]
const AGES = ['Under 18', '18–29', '30–44', '45–59', '60 or over']

const reducedMotion = () => window.matchMedia?.('(prefers-reduced-motion: reduce)').matches || false
const SPLASH_MS = 1100

/* ---------- pieces ---------- */

// Same mark, size and place as the native launch screen, so handing over from one to the other
// shows no change. The timer ends it, not the animation: an animation that never runs (Low Power
// Mode, a backgrounded launch) must not leave someone on a logo.
function Splash({ onDone }) {
  const done = useRef(onDone)
  done.current = onDone
  useEffect(() => { const tm = setTimeout(() => done.current(), reducedMotion() ? 300 : SPLASH_MS); return () => clearTimeout(tm) }, [])
  return <section className="ob4 ob4-splash" aria-label="BARBELL"><img src="/brand/barbell-icon-only.svg" alt="" width="120" height="120" /></section>
}

function Top({ step, steps, onBack, onSkip }) {
  const { position, total } = progressOf(step, steps)
  return <div className="ob4-top">
    <button type="button" className="ob4-back" onClick={onBack} aria-label="Back"><Icon name="chevronLeft" /></button>
    <div className="ob4-track" role="progressbar" aria-label="Questions" aria-valuemin="1" aria-valuemax={total} aria-valuenow={position} aria-valuetext={`Question ${position} of ${total}`}>
      <span style={{ transform: `scaleX(${position / total})` }} />
    </div>
    {onSkip ? <button type="button" className="ob4-skip" onClick={onSkip}>Skip</button> : <span className="ob4-skip" aria-hidden="true" />}
  </div>
}

function Choice({ multi, on, rank, icon, title, sub, disabled, onClick }) {
  return <button type="button" className={'ob4-choice' + (on ? ' on' : '')} role={multi ? 'checkbox' : 'radio'} aria-checked={on} aria-disabled={disabled || undefined}
    aria-label={[title, rank && `priority ${rank}`].filter(Boolean).join(', ')} onClick={onClick}>
    {icon && <span className="ob4-ico"><Icon name={icon} /></span>}
    <span className="ob4-ct"><b>{title}</b>{sub && <small>{sub}</small>}</span>
    <span className={'ob4-mark' + (multi ? '' : ' round')} aria-hidden="true">{on ? (rank || <Icon name="check" />) : null}</span>
  </button>
}
const Chip = ({ on, children, ...rest }) => <button type="button" className={'ob4-chip' + (on ? ' on' : '')} aria-pressed={on} {...rest}>{children}</button>

function ExerciseChips({ ids, onAdd, onRemove, label }) {
  return <div className="ob4-chips">
    {ids.map(id => <Chip key={id} on onClick={() => onRemove(id)} aria-label={`Remove ${exerciseNameFor(EXIDX[id])}`}><span className="capitalize">{exerciseNameFor(EXIDX[id])}</span><Icon name="xmark" /></Chip>)}
    <Chip on={false} onClick={onAdd}><Icon name="plus" />{label}</Chip>
  </div>
}

function NumberInput({ label, unit, value, onChange, max }) {
  return <label className="ob4-field"><span>{label}</span>
    <span className="ob4-num"><input inputMode="decimal" value={value} placeholder="—" maxLength={6} aria-label={`${label} in ${unit}`}
      onChange={e => { const v = e.target.value.replace(',', '.').replace(/[^0-9.]/g, ''); if (v === '' || (Number(v) <= max && /^\d{0,3}(\.\d?)?$/.test(v))) onChange(v) }} /><i>{unit}</i></span>
  </label>
}

/* ---------- the plan ---------- */

function PlanPreview({ plan, name, goals, unit }) {
  const [open, setOpen] = useState(plan.sessions[0]?.key)
  const dayOf = key => plan.schedule.find(x => x.key === key)?.day
  return <>
    <div className="ob4-tags">{goals.map(g => <span key={g}>{g}</span>)}</div>
    <div className="ob4-stats">
      <div><b>{plan.schedule.length}</b><small>{plan.schedule.length === 1 ? 'day a week' : 'days a week'}</small></div>
      <div><b>{plan.minutes}</b><small>minutes at most</small></div>
      <div><b>{7 - plan.schedule.length}</b><small>rest days</small></div>
    </div>
    {plan.sessions.map(s => <div key={s.key} className={'ob4-day' + (open === s.key ? ' open' : '')}>
      <button type="button" aria-expanded={open === s.key} onClick={() => setOpen(o => (o === s.key ? null : s.key))}>
        <span className="ob4-ico"><Icon name={glyphOf(s.emoji)} /></span>
        <span className="ob4-ct"><small>{DAYN[dayOf(s.key)]}</small><b>{s.name}</b><small>{s.ex.length} exercises · about {s.minutes} min</small></span>
        <Icon name={open === s.key ? 'chevronUp' : 'chevronDown'} />
      </button>
      {open === s.key && <ol>{s.ex.map(e => <li key={e.id}><span className="capitalize">{exerciseNameFor(EXIDX[e.id])}</span><i>{exLine(e, unit)}</i></li>)}</ol>}
    </div>)}
    <div className="ob4-why"><h2>Why this plan{name ? `, ${name}` : ''}</h2><ul>{plan.reasons.map(r => <li key={r}>{r}</li>)}</ul></div>
  </>
}

/* ---------- the flow ---------- */

/** `rebuild`: opened from Plan or Home by someone already in the app. Nothing is kept until they accept. */
export default function MobileOnboarding({ rebuild = false }) {
  const nav = useNavigate()
  const S = useStore(s => s.S)
  const update = useStore(s => s.update)
  const chooseLocalMode = useStore(s => s.chooseLocalMode)
  const toast = useUI(s => s.toast)
  const steps = rebuild ? REBUILD_STEPS : STEPS
  const [step, setStep] = useState(() => (rebuild ? 'goals' : resumeStep(S.onboarding)))
  const [splash, setSplash] = useState(() => !rebuild && !S.onboarding?.startedAt && !S.onboarding?.legal)
  const [draft, setDraft] = useState(() => ({ ...S.personalization }))
  const [state, setState] = useState('idle')      // idle | saving | ready | failed
  const [error, setError] = useState('')
  const [weight, setWeight] = useState(() => String((S.bodyweight || []).find(b => b.d === todayISO())?.w || ''))
  const p = rebuild ? draft : { ...S.personalization }
  const heading = useRef(null)
  const scroller = useRef(null)

  const answer = change => {
    const next = { ...p, ...change }
    if (rebuild) setDraft(next)
    else update(s => { s.personalization = { ...s.personalization, ...change } })
  }
  const go = to => {
    setState('idle'); setError('')
    if (!rebuild) update(s => { s.onboarding = { ...s.onboarding, version: ONBOARDING_VERSION, step: to } })
    setStep(to)
  }
  const forward = () => go(nextStep(step, steps))
  const back = () => {
    if (rebuild && step === steps[0]) { nav(-1); return }
    go(prevStep(step, steps))
  }
  useEffect(() => { scroller.current?.scrollTo?.(0, 0); if (step !== 'welcome' && step !== 'name') heading.current?.focus?.({ preventScroll: true }) }, [step, state])

  // The name screen keeps its button above the keyboard.
  const root = useRef(null)
  useEffect(() => {
    const vv = window.visualViewport
    if (!vv || !root.current) return undefined
    const fit = () => root.current?.style.setProperty('--ob4-h', `${Math.round(vv.height)}px`)
    fit(); vv.addEventListener('resize', fit)
    return () => vv.removeEventListener('resize', fit)
  }, [splash])

  const result = useMemo(() => (step === 'plan' ? buildPlan(p, { weekStart: weekStartOf(S) }) : null),
    [step, JSON.stringify(p), S.weekStart])

  const start = () => {
    update(s => { s.onboarding = { ...s.onboarding, version: ONBOARDING_VERSION, startedAt: Date.now(), step: 'name', legal: s.onboarding?.legal || { termsVersion: LOCAL_ONLY ? 'draft-1' : '1.0', acceptedAt: Date.now() } } })
    setStep('name')
  }
  const store = { get: () => useStore.getState().S, update }
  const durable = MOBILE ? { save: nativeSave, load: nativeLoad } : null
  const save = async replaceWeek => {
    setState('saving'); setError('')
    try {
      const { kept } = await savePlan({ store, durable, plan: result.plan, answers: p, replaceWeek, finish: rebuild ? null : finished('plan') })
      if (rebuild) {
        nav('/plan', { replace: true })
        toast(kept.length ? 'Plan added. Days that already had a routine were left as they are.' : 'Your new plan is ready')
      } else setState('ready')
    } catch (e) { setError(e.message || 'The plan was not saved.'); setState('failed') }
  }
  const accept = () => {
    if (state === 'saving') return
    const busy = Object.values(S.week || {}).some(ids => [].concat(ids || []).some(id => S.routines.some(r => r.id === id)))
    if (!busy) { save(false); return }
    confirmSheet({
      title: 'Replace your weekly schedule?',
      message: 'The new sessions take over your week. Your current routines stay in your list, and logged workouts are not touched.',
      confirmText: 'Replace schedule', onConfirm: () => save(true)
    })
  }
  const manual = async () => {
    update(finished('manual'))
    await chooseLocalMode()
    nav('/plan', { replace: true })
  }
  const enter = async () => { await chooseLocalMode(); nav('/home', { replace: true }) }
  const legal = Sheet => useUI.getState().openSheet(close => <Sheet close={close} />)

  if (splash) return <Splash onDone={() => setSplash(false)} />

  if (step === 'welcome') return <section className="ob4 ob4-welcome">
    <div className="ob4-hero"><img src="/brand/barbell-icon-only.svg" alt="" width="120" height="120" /><h1>Welcome to BARBELL</h1><p>Your workout. Your progress.</p></div>
    <div className="ob4-foot">
      <Button variant="primary" onClick={start}>Get started</Button>
      <p className="ob4-note">No account needed.</p>
      <p className="ob4-legal">By continuing you accept the <button onClick={() => legal(LOCAL_ONLY ? LocalTerms : TermsReader)}>Terms</button> and <button onClick={() => legal(LOCAL_ONLY ? LocalPrivacy : PrivacyReader)}>Privacy Policy</button>.</p>
    </div>
  </section>

  if (state === 'ready') {
    const first = result?.plan?.sessions[0], day = result?.plan?.schedule[0]?.day
    return <section className="ob4 ob4-ready">
      <div className="ob4-hero"><span className="ob4-done"><Icon name="check" /></span>
        <h1 ref={heading} tabIndex={-1}>Your training starts here.</h1>
        <p>{result.plan.sessions.length === 1 ? 'Your session is' : `Your ${result.plan.sessions.length} sessions are`} saved on this {LOCAL_ONLY ? 'iPhone' : 'phone'}.{first && ` The week opens with ${first.name} on ${DAYN[day]}.`}</p>
      </div>
      <div className="ob4-foot"><Button variant="primary" onClick={enter}>Let’s get stronger</Button></div>
    </section>
  }

  const kit = p.equipment || KIT_FOR_PLACE[p.environment] || []
  const goals = (p.goals || []).filter(g => GOALS.includes(g))
  const days = p.weekdays || []
  const pick = (key, ids) => exercisePicker(ex => { if (ex?.id && EXIDX[ex.id] && !ids.includes(ex.id)) answer({ [key]: [...ids, ex.id] }) })
  const screens = {
    name: ['What should we call you?', 'Used only to greet you in the app.',
      <input key="i" id="ob4-name" className="input ob4-input" aria-label="Your name" autoComplete="given-name" autoCapitalize="words" autoCorrect="off" spellCheck={false} enterKeyHint="next" placeholder="Your name"
        maxLength={NAME_MAX * 2} value={p.displayName || ''} onChange={e => answer({ displayName: e.target.value })} />],
    goals: ['What are your fitness goals?', `Choose up to ${MAX_GOALS}. The first one shapes your plan most.`,
      <div key="g" className="ob4-list" role="group" aria-label="Goals">{GOALS.map((g, i) => <Choice key={g} multi on={goals.includes(g)} rank={goals.indexOf(g) + 1 || null} icon={GOAL_ICON[i]} title={g} sub={GOAL_SUB[i]}
        disabled={!goals.includes(g) && goals.length >= MAX_GOALS} onClick={() => answer({ goals: toggleGoal(goals, g) })} />)}</div>],
    experience: ['How experienced are you?', 'This sets which exercises you start with.',
      <div key="e" className="ob4-list" role="radiogroup" aria-label="Experience">{LEVELS.map((l, i) => <Choice key={l} on={p.experience === l} title={l} sub={LEVEL_SUB[i]} onClick={() => answer({ experience: l })} />)}</div>],
    place: ['Where do you usually train?', null,
      <div key="p" className="ob4-list" role="radiogroup" aria-label="Place">{PLACES.map((x, i) => <Choice key={x} on={p.environment === x} icon={PLACE_ICON[i]} title={x} sub={PLACE_SUB[i]}
        onClick={() => answer(p.environment === x ? {} : { environment: x, equipment: KIT_FOR_PLACE[x] })} />)}</div>],
    equipment: ['What equipment can you use?', 'Leave everything off to train with body weight only.',
      <div key="k" className="ob4-list tight" role="group" aria-label="Equipment">{KITS.map(([k, label, icon]) => <Choice key={k} multi on={kit.includes(k)} icon={icon} title={label}
        onClick={() => answer({ equipment: kit.includes(k) ? kit.filter(x => x !== k) : [...kit, k] })} />)}</div>],
    days: ['How often can you train?', 'Pick a number you can keep most weeks.',
      <div key="d" className="ob4-grid" role="radiogroup" aria-label="Days a week">{[1, 2, 3, 4, 5, 6].map(n => <button key={n} type="button" role="radio" aria-checked={p.daysPerWeek === n} className={p.daysPerWeek === n ? 'on' : ''} onClick={() => answer(withDays(p, n))}><b>{n}</b><small>{n === 1 ? 'day' : 'days'}</small></button>)}</div>],
    minutes: ['How much time do you have?', 'For one session, rest included.',
      <div key="m" className="ob4-grid" role="radiogroup" aria-label="Minutes">{DURATIONS.map(n => <button key={n} type="button" role="radio" aria-checked={p.duration === n} className={p.duration === n ? 'on' : ''} onClick={() => answer({ duration: n })}><b>{n}</b><small>min</small></button>)}</div>],
    body: ['A few details about you', 'Optional. They stay on this phone and do not change your plan.',
      <div key="b" className="ob4-stack">
        <div className="ob4-row"><span>Weight unit</span><div className="ob4-chips">{['kg', 'lb'].map(u => <Chip key={u} on={S.unit === u} onClick={() => update(s => { s.unit = u })}>{u}</Chip>)}</div></div>
        <NumberInput label="Body weight" unit={S.unit} max={999} value={weight} onChange={setWeight} />
        <NumberInput label="Height" unit="cm" max={260} value={p.heightCm == null ? '' : String(p.heightCm)} onChange={v => answer({ heightCm: v === '' ? null : v })} />
        <div className="ob4-block"><span>Age</span><div className="ob4-chips">{AGES.map(a => <Chip key={a} on={p.ageRange === a} onClick={() => answer({ ageRange: p.ageRange === a ? null : a })}>{a}</Chip>)}</div></div>
      </div>],
    prefs: ['Anything to work around?', 'Optional. Barbell leaves out the exercises that load these areas hardest. This is not medical advice.',
      <div key="x" className="ob4-stack">
        <div className="ob4-chips">{LIMIT_LABEL.map(([k, l]) => { const cur = p.limits || []; return <Chip key={k} on={cur.includes(k)} onClick={() => answer({ limits: cur.includes(k) ? cur.filter(x => x !== k) : [...cur, k] })}>{l}</Chip> })}</div>
        <div className="ob4-block"><span>Exercises you like</span><ExerciseChips ids={p.preferEx || []} label="Add" onAdd={() => pick('preferEx', p.preferEx || [])} onRemove={id => answer({ preferEx: p.preferEx.filter(x => x !== id) })} /></div>
        <div className="ob4-block"><span>Exercises to avoid</span><ExerciseChips ids={p.avoidEx || []} label="Add" onAdd={() => pick('avoidEx', p.avoidEx || [])} onRemove={id => answer({ avoidEx: p.avoidEx.filter(x => x !== id) })} /></div>
      </div>],
    schedule: ['Which days suit you?', days.length === p.daysPerWeek ? 'You can move a session any time.' : `Choose ${p.daysPerWeek}. You have ${days.length} selected.`,
      <div key="s" className="ob4-stack">
        <div className="ob4-week" role="group" aria-label="Training days">{weekOrder(weekStartOf(S)).map(d => <button key={d} type="button" role="checkbox" aria-checked={days.includes(d)} aria-label={DAYN[d]} className={days.includes(d) ? 'on' : ''}
          onClick={() => answer({ weekdays: days.includes(d) ? days.filter(x => x !== d) : [...days, d] })}>{DAYS[d]}</button>)}</div>
        {days.length !== p.daysPerWeek && <Button size="sm" variant="ghost" onClick={() => answer({ weekdays: DEFAULT_DAYS[p.daysPerWeek] || [] })}>Use a spread week</Button>}
        <label className="ob4-row"><span>Usual time <em>optional</em></span><input className="timef" type="time" value={p.trainingTime || ''} onChange={e => answer({ trainingTime: e.target.value || null })} /></label>
        <p className="ob4-note left">Reminders are off. You can turn them on later in Settings.</p>
      </div>],
    plan: [rebuild ? 'Your new plan' : p.displayName ? `${cleanName(p.displayName)}, here’s your plan` : 'Here’s your plan', null,
      !result?.ok ? <p key="n" className="ob4-error" role="alert">{result?.error}</p>
        : <PlanPreview key={result.plan.id} plan={result.plan} name={cleanName(p.displayName)} goals={goals} unit={S.unit} />]
  }
  const [title, sub, body] = screens[step]

  const leaveBody = () => {
    const w = Number(weight)
    // One weigh-in for today, replaced rather than repeated when someone goes back and forth.
    if (w >= 20) update(s => { const d = todayISO(); s.bodyweight = [...(s.bodyweight || []).filter(b => b.d !== d), { d, w, t: Date.now() }] })
    const h = Number(p.heightCm)
    answer({ heightCm: h >= 90 ? h : null })
    forward()
  }
  const submit = e => {
    e?.preventDefault?.()
    if (!answered(step, step === 'equipment' ? { equipment: kit } : p)) return
    if (step === 'name') { document.activeElement?.blur?.(); answer({ displayName: cleanName(p.displayName) }) }
    if (step === 'equipment' && !p.equipment) answer({ equipment: kit })
    if (step === 'body') { leaveBody(); return }
    forward()
  }
  const ok = answered(step, step === 'equipment' ? { equipment: kit } : p)

  return <form ref={root} className={'ob4 ob4-q ob4-' + step} onSubmit={submit} noValidate>
    <Top step={step} steps={steps} onBack={back} onSkip={OPTIONAL.has(step) ? (step === 'name' ? () => { answer({ displayName: '' }); forward() } : forward) : null} />
    <div className="ob4-scroll" ref={scroller}>
      <div className="ob4-body" key={step}>
        <h1 ref={heading} tabIndex={-1}>{title}</h1>
        {sub && <p className="ob4-sub">{sub}</p>}
        {body}
      </div>
    </div>
    <div className="ob4-foot">
      {step !== 'plan' ? <Button type="submit" variant="primary" disabled={!ok}>{step === 'schedule' ? 'Build my plan' : 'Continue'}</Button> : <>
        {state === 'failed' && <p className="ob4-error" role="alert">{error}</p>}
        {result?.ok && <Button type="button" variant="primary" disabled={state === 'saving'} onClick={accept}>{state === 'saving' ? 'Saving your plan…' : state === 'failed' ? 'Try again' : 'Use this plan'}</Button>}
        <div className="ob4-alt">
          {result?.ok && <button type="button" disabled={state === 'saving'} onClick={() => answer({ planVariant: (p.planVariant || 0) + 1 })}>Show another</button>}
          <button type="button" disabled={state === 'saving'} onClick={() => go('goals')}>Edit answers</button>
          {!rebuild && <button type="button" disabled={state === 'saving'} onClick={manual}>Set up myself</button>}
        </div>
      </>}
    </div>
  </form>
}
