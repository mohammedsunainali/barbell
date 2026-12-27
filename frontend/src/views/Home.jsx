import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useStore } from '../store/useStore.js'
import { effectiveRoutineIds, exLine, setsDoneActive, streakWeeks, lastBW } from '../lib/history.js'
import { fmtNum, fmtDate, todayISO, isoOf, uid, exCount, weekStartOf, weekDayOffset, DAYS, DAYN } from '../lib/format.js'
import { t, dateLocale, exerciseNameFor } from '../lib/i18n.js'
import { bwSheet, goalSheet, dayOverrideSheet, calendarSheet, menuSheet, exerciseDetailSheet, startFlow, bwDeltaColor } from '../sheets.jsx'
import { homeState, weekProgress } from '../lib/home-state.js'
import { EXIDX } from '../lib/exercises.js'
import LineChart from '../components/LineChart.jsx'
import Icon from '../components/Icon.jsx'
import { Button } from '../components/ui.jsx'
import { tappable } from '../lib/use-sheet-keyboard.js'
import { glyphOf, DEFAULT_GLYPH } from '../lib/glyphs.js'

const greeting = h => (h < 5 ? 'Good evening' : h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening')

// Home = what to do now + a quick glance. Deep charts & history live in Stats. Which of its many
// situations applies is decided in lib/home-state.js; this file only says it.
export default function Home() {
  const nav = useNavigate()
  const S = useStore(s => s.S)
  const update = useStore(s => s.update)
  const user = useStore(s => s.user)
  const displayName = S.personalization?.displayName || user?.name || ''
  const [weekOffset, setWeekOffset] = useState(0)
  const [showEx, setShowEx] = useState(false)

  const today = new Date(), iso = todayISO()
  const h = homeState(S, iso)
  const week = weekProgress(S, iso)
  const name = h.routines.map(r => r.name).join(' + ')
  const ids = h.routines.map(r => r.id)
  const nextLine = h.next && `${h.next.routines.map(r => r.name).join(' + ')}, ${t(DAYN[h.next.weekday])}`
  const bw = lastBW(S)
  const prevBW = S.bodyweight.length > 1 ? S.bodyweight[S.bodyweight.length - 2] : null
  const delta = bw && prevBW ? bw.w - prevBW.w : null
  const bwPoints = S.bodyweight.slice(-30).map(b => ({ t: b.t || new Date(b.d).getTime(), y: b.w, d: b.d }))

  const card = {
    active: { label: 'In progress', title: S.active?.name, sub: S.active && `${setsDoneActive(S.active)} sets done`, icon: 'timer', status: 'Your workout is still open.' },
    planned: { label: h.doneToday ? 'Also today' : 'Today’s workout', title: name, sub: [exCount(h.exercises), `about ${h.minutes} min`, h.moved && t('rescheduled')].filter(Boolean).join(' · '), icon: glyphOf(h.routines[0]?.emoji), status: 'Your plan is ready.' },
    empty: { label: 'Today’s workout', title: name, sub: 'This routine has no exercises yet.', icon: glyphOf(h.routines[0]?.emoji), status: 'One step left before you train.' },
    done: { label: 'Today', title: h.doneToday?.name ? t('{0} — done', h.doneToday.name) : t('Workout done'), sub: nextLine && `Next: ${nextLine}`, icon: 'checkCircle', status: 'Today’s training is complete.' },
    rest: { label: 'Today', title: h.skipped ? 'Skipped today' : t('Rest day'), sub: nextLine && `Next: ${nextLine}`, icon: 'moon', status: h.skipped ? 'Your plan carries on from the next session.' : 'Recovery is part of the plan.' },
    unscheduled: { label: 'Your week', title: 'No days planned', sub: 'You have routines, but none on a day.', icon: 'calendar', status: 'Give your routines a day.' },
    none: { label: 'Your plan', title: 'Let’s build your plan', sub: 'A few questions, and you get a week that fits.', icon: 'sparkles', status: 'Set up a plan when you’re ready.' }
  }[h.kind]

  // A session on top of the plan. Every line starts or schedules something real.
  const extra = () => {
    const others = S.routines.filter(r => !ids.includes(r.id) && r.ex.length)
    const free = []
    for (let i = 1; i <= 7; i++) { const d = new Date(today); d.setDate(d.getDate() + i); if (!effectiveRoutineIds(S, isoOf(d)).length) free.push(isoOf(d)) }
    const pickRoutine = (title, go) => menuSheet({ title, items: others.map(r => ({ icon: glyphOf(r.emoji), label: r.name, sub: exCount(r.ex.length), onClick: () => go(r) })) })
    menuSheet({
      title: 'Add extra workout',
      items: [
        { icon: 'shuffle', label: 'Freestyle workout', sub: 'Start now and pick exercises as you go', onClick: () => startFlow([]) },
        others.length && { icon: 'dumbbell', label: 'One of your routines', sub: 'Start it now', onClick: () => pickRoutine('Which routine?', r => startFlow([r.id])) },
        others.length && h.kind === 'planned' && { icon: 'plus', label: 'Add to today’s session', sub: `Train it together with ${name}`, onClick: () => pickRoutine(`Add to ${name}`, r => startFlow([...ids, r.id])) },
        S.routines.length && free.length && { icon: 'calendar', label: 'Plan it for another day', sub: 'Choose one of your free days this week', onClick: () => menuSheet({ title: 'Which day?', items: free.map(d => ({ icon: 'calendar', label: fmtDate(d, true), onClick: () => dayOverrideSheet(d) })) }) },
        { icon: 'pencil', label: 'Create a routine', sub: 'Build it yourself and keep it', onClick: () => { const r = { id: uid(), name: t('New routine'), emoji: DEFAULT_GLYPH, ex: [] }; update(s => { s.routines.push(r) }); nav('/plan/r/' + r.id) } }
      ].filter(Boolean)
    })
  }

  const ws = weekStartOf(S)
  // The first day of the shown week. Named for the role, not for Monday — which day that is
  // is the setting.
  const wkStart = new Date(today)
  wkStart.setDate(today.getDate() - weekDayOffset(today.getDay(), ws) + weekOffset * 7)
  const doneDays = new Set(S.workouts.map(w => w.d))
  const strip = []
  for (let i = 0; i < 7; i++) {
    const d = new Date(wkStart); d.setDate(wkStart.getDate() + i)
    const day = isoOf(d)
    const planned = effectiveRoutineIds(S, day).length > 0, ovr = S.dayPlan[day] !== undefined, done = doneDays.has(day)
    const state = done ? 'done' : ovr && planned ? 'ovr' : planned ? 'plan' : ''
    strip.push(<div key={i} className={'wday ' + state + (day === iso ? ' today' : '')} aria-current={day === iso ? 'date' : undefined}
      aria-label={`${fmtDate(day, true)}, ${done ? 'trained' : planned ? 'planned' : 'rest'}`} {...tappable(() => dayOverrideSheet(day))}>
      <div className="lbl">{t(DAYS[d.getDay()])}</div><div className="num">{done ? <Icon name="check" /> : d.getDate()}</div></div>)
  }
  const wkEnd = new Date(wkStart); wkEnd.setDate(wkStart.getDate() + 6)
  const short = d => `${d.getDate()} ${d.toLocaleDateString(dateLocale(), { month: 'short' })}`
  const wkLabel = weekOffset === 0 ? t('This week') : `${short(wkStart)} – ${short(wkEnd)}`

  return <div className="narrow home">
    <div className="home-brand">
      <img src="/brand/barbell-icon-only.svg" alt="" width="36" height="36" /><span>BARBELL</span>
      <button className="iconbtn" onClick={() => nav('/settings')} aria-label={t('Settings')}><Icon name="gear" /></button>
    </div>
    <div className="home-hero"><h1>{greeting(today.getHours())}{displayName && `, ${displayName}`}.</h1><p>{card.status}</p></div>

    {S.leftServer && <div className="card home-notice" role="status">
      <b>This version keeps everything on your iPhone</b>
      <p>Syncing with a server has been removed. Your plan, workouts and body weight are all here. Export a backup in Profile if you change phones.</p>
      <Button size="sm" onClick={() => update(s => { delete s.leftServer })}>Got it</Button>
    </div>}

    <section className={'card home-next is-' + h.kind} aria-label={card.label}>
      <div className="home-next-top"><span>{card.label}</span>{week.planned > 0 && <small>{week.done} / {week.planned} {t('this week')}</small>}</div>
      <div className="home-next-main"><span className="home-next-ico"><Icon name={card.icon} /></span><div><h2>{card.title}</h2>{card.sub && <p>{card.sub}</p>}</div></div>
      {h.kind === 'active' && <Button variant="primary" icon="play" onClick={() => nav('/workout')}>{t('Continue Workout')}</Button>}
      {h.kind === 'planned' && <>
        <Button variant="primary" icon="play" onClick={() => startFlow(ids)}>{t('Start Workout')}</Button>
        <div className="home-next-alt">
          <button aria-expanded={showEx} onClick={() => setShowEx(v => !v)}>{showEx ? 'Hide exercises' : 'View exercises'}</button>
          <button onClick={() => dayOverrideSheet(iso)}>Move or skip</button>
        </div>
        {showEx && <ol className="home-ex">{h.routines.flatMap(r => r.ex).map((e, i) => <li key={i} {...tappable(() => EXIDX[e.id] && exerciseDetailSheet(EXIDX[e.id]))}><span className="capitalize">{exerciseNameFor(EXIDX[e.id])}</span><i>{exLine(e, S.unit)}</i></li>)}</ol>}
      </>}
      {h.kind === 'empty' && <Button variant="primary" icon="plus" onClick={() => nav('/plan/r/' + h.routines[0].id)}>Add exercises</Button>}
      {h.kind === 'rest' && (h.skipped
        ? <Button icon="reset" onClick={() => update(s => { delete s.dayPlan[iso] })}>Undo skip</Button>
        : h.next && <Button icon="play" onClick={() => startFlow(h.next.routines.map(r => r.id))}>Do it today instead</Button>)}
      {h.kind === 'unscheduled' && <Button variant="primary" icon="calendar" onClick={() => nav('/plan')}>{t('Plan your workout')}</Button>}
      {h.kind === 'none' && <>
        <Button variant="primary" onClick={() => nav('/plan/new')}>Build my plan</Button>
        <div className="home-next-alt"><button onClick={() => nav('/plan')}>{t('Plan your workout')} myself</button></div>
      </>}
    </section>
    {h.kind !== 'active' && <Button className="home-extra" icon="plus" onClick={extra}>Add extra workout</Button>}

    <div className="home-tiles">
      <button onClick={() => nav('/history')}><b>{S.workouts.length}</b><small>{S.workouts.length === 1 ? 'Workout' : 'Workouts'}</small></button>
      <button onClick={() => bwSheet()}><b>{bw ? `${fmtNum(bw.w)} ${S.unit}` : '—'}</b><small>{t('Body weight')}</small></button>
      <button onClick={() => calendarSheet()}><b>{streakWeeks(S)}</b><small>Week streak</small></button>
    </div>

    <div className="home-week">
      <div className="row between">
        <h2>{wkLabel}</h2>
        <div className="row"><button className="iconbtn" onClick={() => setWeekOffset(w => w - 1)} aria-label="Previous week"><Icon name="chevronLeft" /></button>
          <button className="iconbtn" onClick={() => setWeekOffset(w => w + 1)} aria-label="Next week"><Icon name="chevronRight" /></button></div>
      </div>
      <div className="week">{strip}</div>
    </div>

    {/* Jump to the gym check-in cards (QR membership codes). Shown here as a quick tap on
        arrival at the gym; folds away per user via the "Gym check-in" switch in Settings. */}
    {S.checkIn !== false && (
      <div className="card tappable" style={{ cursor: 'pointer' }} {...tappable(() => nav('/checkin'))}>
        <div className="row between">
          <div className="row" style={{ gap: 9 }}>
            <span className="lrow-i" style={{ background: 'var(--blue)' }}><Icon name="qr" /></span>
            <div>
              <div className="lbl2">{t('At the gym')}</div>
              <div className="ttl">{t('Check in')}</div>
            </div>
          </div>
          <Icon name="chevronRight" className="chev" />
        </div>
      </div>
    )}

    <div className="card">
      <div className="row between bw-head" style={{ marginBottom: 6 }}>
        <h2 style={{ margin: 0 }}>{t('Body weight')}</h2>
        <div className="row" style={{ gap: 8 }}>
          <Button size="sm" icon="target" style={S.targetW ? { color: 'var(--yellow-text)' } : undefined} onClick={goalSheet}>{S.targetW ? fmtNum(S.targetW) : t('Goal')}</Button>
          <Button size="sm" icon="plus" onClick={() => bwSheet()}>{t('Log')}</Button>
        </div>
      </div>
      {bw ? <>
        <div className="row" style={{ gap: 8, alignItems: 'baseline' }}>
          <div className="big">{fmtNum(bw.w)} <span className="muted" style={{ fontSize: '1rem' }}>{S.unit}</span></div>
          {/* only when it actually moved — an unchanged weight used to read as "− 0" */}
          {!!delta && (
            <span className="small row" style={{ gap: 2, fontWeight: 500, color: bwDeltaColor(delta, bw.w) }}>
              <Icon name={delta > 0 ? 'arrowUp' : 'arrowDown'} style={{ fontSize: 12 }} />
              {fmtNum(Math.abs(delta))}
            </span>
          )}
          <span className="dim small" style={{ marginLeft: 'auto' }}>{fmtDate(bw.d, true)}</span>
        </div>
        {S.targetW && (
          <div className="small row" style={{ color: 'var(--yellow-text)', marginTop: 4, gap: 5 }}>
            <Icon name="target" style={{ fontSize: 13 }} />
            <span>{t('Goal')} {fmtNum(S.targetW)} {S.unit} · {Math.abs(S.targetW - bw.w) < 0.05 ? t('reached!') : t(S.targetW > bw.w ? '{0} to gain' : '{0} to lose', fmtNum(Math.abs(S.targetW - bw.w)) + ' ' + S.unit)}</span>
          </div>
        )}
        <div className="chart" style={{ marginTop: 8 }}><LineChart points={bwPoints} h={130} unit={S.unit} goal={S.targetW} /></div>
      </> : <div className="muted small">{S.weighIn === false
        ? t('No entries yet — log your weight to start the curve.')
        : t("No entries yet — log your weight to start the curve. It's also asked before every workout.")}</div>}
    </div>

  </div>
}
