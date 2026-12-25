// Expected results for the CSV import, produced by the web importer. TZ=UTC node ios-native/scripts/golden-import.mjs
import { writeFileSync } from 'node:fs'
import { parseImport, matchExercise, matchHevyTitle, bpFromName, parseWhen } from '../../frontend/src/lib/import-csv.js'
import { HEVY_TITLE_MAP } from '../../frontend/src/lib/hevy-id-map.js'
import { EXDB } from '../../frontend/src/lib/exercises.js'
const files = [
  ['strong', 'kg', 'Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,Notes,Workout Notes,RPE\n2024-03-07 18:51:52,"Push, heavy",1h 5m,Bench Press (Barbell),1,60,8,0,0,"said ""easy""",,7.5\n2024-03-07 18:51:52,"Push, heavy",1h 5m,Bench Press (Barbell),2,62.5,8,0,0,,,8\n2024-03-07 18:51:52,"Push, heavy",1h 5m,Grip Trainer,1,40,12,0,0,,,\n2024-03-09 07:10:00,Run,30m,Running,1,0,0,5,1800,,,\n,,,Broken,1,1,1,,,,,\n'],
  ['hevy', 'kg', 'title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_kg,reps,distance_km,duration_seconds,rpe\r\n"Leg day","22 Dec 2025, 08:00","22 Dec 2025, 09:05","","Squat (Barbell)",,"",0,"warmup",20,10,,,\r\n"Leg day","22 Dec 2025, 08:00","22 Dec 2025, 09:05","","Squat (Barbell)",,"",1,"normal",100,5,,,9\r\n"Leg day","22 Dec 2025, 08:00","22 Dec 2025, 09:05","","Leg Press (Machine)",,"",0,"normal",180,12,,,0\r\n'],
  ['fitnotes', 'kg', 'Date,Exercise,Category,Weight,Weight Unit,Reps,Distance,Distance Unit,Time,Comment\n2020-12-30,Flat Barbell Bench Press,Chest,185,lbs,5,,,,\n2020-12-30,Lat Pulldown,Back,60,kgs,10,,,,good\n2020-12-31,Cycling,Cardio,,,,10,km,0:30:00,\n2020-12-31,My Move,Shoulders,10,kgs,"12",,,,\n'],
  ['fitnotes-lb', 'lb', 'Date,Exercise,Category,Weight (kg),Weight (lbs),Reps,Distance,Distance Unit,Time,Notes,Kind\n2021-01-02,Deadlift,Back,100,,5,,,,,\n2021-01-02,Deadlift,Back,105,,5,,,,,\n'],
  ['loose', 'kg', '\uFEFFworkout date,exercise,weight,reps,rir\n07/03/2024,Chin Ups,"12,5",8,0\n13/03/2024,Stiff-Legged Deadlift,80,8,2\n'],
  ['weight', 'kg', 'Date,Weight (lbs)\n2024-01-01,176\n2024-01-02,175.4\n2024-01-02,175\nnope,1\n'],
  ['none', 'kg', 'a,b\n1,2\n'], ['empty', 'kg', '']
].map(([name, unit, text]) => {
  const r = parseImport(text, { unit })
  const custom = Object.fromEntries((r.customEx || []).map(c => [c.id, c.n]))
  return { name, unit, text, error: r.error || null, kind: r.kind || null, source: r.source || null, sets: r.sets ?? null, skipped: r.skipped ?? null, warmups: r.warmups ?? null, matched: r.matched ?? null, converted: !!r.converted,
    custom: (r.customEx || []).map(c => [c.n, c.bp]), weights: (r.bodyweight || []).map(b => [b.d, b.w]),
    workouts: (r.workouts || []).map(w => ({ d: w.d, start: w.start, end: w.end, name: w.name, vol: w.vol, entries: w.entries.map(e => ({ id: custom[e.id] ? '*' + custom[e.id] : e.id, topW: e.topW, sets: e.sets.map(s => ({ w: s.w ?? null, r: s.r ?? null, min: s.min ?? null, speed: s.speed ?? null, rpe: s.rpe ?? null, rir: s.rir ?? null, warm: s.phase === 'warmup' })) })) })) }
})
const names = [...new Set([...Object.keys(HEVY_TITLE_MAP), ...EXDB.filter((_, i) => i % 5 === 0).map(e => e.n.split(' ').reverse().join(' ')), ...EXDB.filter((_, i) => i % 7 === 0).map(e => e.n.split(' ').slice(1).join(' ')), 'Pull-ups', 'DB curls', 'OHP', 'Smith Machine Squat', 'Chest Supported T Row Neutral Grip', 'Nordic curl', 'Wrist curl', 'Assault bike', ''])]
writeFileSync(new URL('../BarbellCore/Tests/BarbellCoreTests/Fixtures/import.json', import.meta.url), JSON.stringify({ files,
  names: names.map(n => [n, matchExercise(n) || '', matchHevyTitle(n) || '', bpFromName(n) || '']),
  dates: ['2020-12-30 18:51:52', '2024-03-07', '2024/3/7', '2024.03.07T06:05', '22 Dec 2025, 08:00', 'Dec 22, 2025 08:00', 'March 3 2024', '07/03/2024', '03/27/2024', '27.03.2024, 9:15', 'x', ''].map(s => { const w = parseWhen(s); return [s, w?.d || '', w?.t ?? -1] }) }))
console.log(files.map(f => [f.name, f.error || f.kind, f.sets].join(' ')).join('\n'), names.length)
