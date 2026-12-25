# Plan generator

Code: `BarbellCore/Plan/PlanBuilder.swift`. Fixed rules, the same answers always give the same plan. It is not described as AI in the app.

| Days | Week |
|---|---|
| 1–3 | Full body A, B, C |
| 4 | Upper, lower, upper, lower |
| 5 | Push, pull, legs, upper, lower (beginners: upper/lower with a mobility day) |
| 6 | Push, pull, legs, twice (beginners: upper/lower with mobility and conditioning) |

Without weights, weeks of 4 or more days stay full body. With "Stamina & Mobility" first, strength alternates with conditioning and mobility.

| First goal | Main reps | Other reps | Rest, main / other |
|---|---|---|---|
| Strength & Conditioning | 5–6 | 8–10 | 150 / 75 s |
| Bodybuilding, Muscle Gain | 6–8 | 10–12 | 120 / 75 s |
| Fat Loss | 8–10 | 12–15 | 75 / 45 s |
| Stamina & Mobility | 12–15 | 12–15 | 60 / 45 s |
| General Fitness | 8–10 | 10–12 | 90 / 60 s |

- Beginners start at 8 reps or more. Bodyweight exercises use 8–12, 10–15 or 12–20 by level.
- A session never exceeds the chosen minutes, warm-up and rest included.
- **No weight is ever guessed.** Weights start empty and grow from what is logged.
- Exercises that load a named limit (knees, lower back, shoulders, wrists, impact) are left out.
- A plan is checked before saving. If too few exercises remain, the app says what to change.

The rules have not been reviewed by a qualified trainer.
