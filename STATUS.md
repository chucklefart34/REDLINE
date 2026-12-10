# Project status — Milestone 2

## Verified
- Runs in **Godot 4.3** with no script errors. The headless integration tests (`tests/test_runner.tscn`) pass: the car settles on its suspension, drives forward, upshifts, holds the rev limiter, does 0–100 km/h in 8.9 s, stops from 100 km/h in about 37 m, steers the right way, and saves and loads correctly.
- `tools/validate_sim.py` passes every check (data integrity, stock numbers, engine lessons, fitment).
- The Windows export and the iOS Xcode-project export both succeed. CI builds the .ipa on macOS.
- Fixed during testing: Godot's default rigid-body damping was acting like a 2 kN parachute at 70 km/h, so it's now disabled (drag is simulated properly).

## Milestone 2 (verified by tests)
- **Forced induction:** two turbo kits (TR25 and the laggier, stronger TR28) and a Roots supercharger, plus side-mount and front-mount intercoolers and a turbo manifold. A turbo needs the manifold, and boost needs a tunable ECU. The stock ECU runs lean and can't pull timing, so the inspection flags it as critical.
- **Boost model:** charge density = pressure ratio × temperature correction. Compression heats the air and the intercooler removes a share of that heat. A knock index from compression, boost and charge temperature decides the outcome: a tunable ECU retards timing (losing power), while a stock ECU detonates (logged for M6 damage).
- **Turbo lag** is live in the car: boost builds only with exhaust energy (rpm and throttle). Test: 0.02 bar after 1 s, peaking at 0.53 bar. The turbo car does 0–100 km/h in 7.0 s (stock: 8.7 s).
- **Engine temperature** is live: heat from power output, thermostat, airflow from road speed, and a fan at standstill. Above 112 °C the ECU reduces power.
- **Differential** is live: an open diff limits drive to what the spinning wheel can hold; an LSD biases torque to the wheel with grip.
- **Tuning** (bench Tune section): rev limit and boost with a tunable ECU, final drive with an adjustable diff, and individual gear ratios with the close-ratio box. Each control only appears when the parts allow it. The inspection explains gear gaps and the powerband.
- Abuse counters (overheating, knock, time on the limiter, clutch slip, peak rpm) are recorded for the damage model.
- Better low-rpm torque shape (the torque curve falls off more gently below the peak).

## Known simplifications (planned upgrades)
| Area | Now | Planned |
|---|---|---|
| Damage | Abuse is logged, but nothing breaks yet | Failure ladder driven by the logs (M6) |
| Alignment | Not adjustable | Camber/toe/caster affecting grip and wear (M3) |
| Visuals | Procedural placeholder body and wheels (fitment is to scale) | Authored low-poly models with LODs (M9) |
| Garage | 2D parts bench | 3D garage with lift, hood and install time (M4) |
| Parts | Swapped parts arrive new and free | Inventory, economy and used parts with hidden wear (M7) |
| Audio | None | Engine sound driven by rpm, load and boost (M9) |

## Next: Milestone 3
Suspension geometry and stance: camber, toe and caster, ride height and track adjustment on coilovers, tyre temperature and wear, and visual fitment (camber and poke shown on the car).
