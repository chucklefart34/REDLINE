# Project status — Milestone 1

## Verified
- Runs in **Godot 4.3** with no script errors. The headless integration tests (`tests/test_runner.tscn`) pass: the car settles on its suspension, drives forward, upshifts, holds the rev limiter, does 0–100 km/h in 8.9 s, stops from 100 km/h in about 37 m, steers the right way, and saves and loads correctly.
- `tools/validate_sim.py` passes every check (data integrity, stock numbers, engine lessons, fitment).
- The Windows export and the iOS Xcode-project export both succeed. CI builds the .ipa on macOS.
- Fixed during testing: Godot's default rigid-body damping was acting like a 2 kN parachute at 70 km/h, so it's now disabled (drag is simulated properly).

## Known simplifications (planned upgrades)
| Area | Now | Planned |
|---|---|---|
| Differential | Equal torque split; LSD only changes the spec text | Per-wheel torque transfer (M2) |
| Engine temperature | Static cooling-margin warning | Coolant/oil temperature simulated over time (M2/M6) |
| Forced induction | Not yet in the data | Turbo/supercharger, boost, intercooler (M2) |
| Alignment | Not adjustable | Camber/toe/caster affecting grip and wear (M3) |
| Visuals | Procedural placeholder body and wheels (fitment is to scale) | Authored low-poly models with LODs (M9) |
| Garage | 2D parts bench | 3D garage with lift, hood and install time (M4) |
| Parts | Swapped parts arrive new and free | Inventory, economy and used parts with hidden wear (M7) |
| Audio | None | Engine sound driven by rpm and load (M9) |

## Next: Milestone 2
Turbo/supercharger and intercooler parts, boost and knock modelling, live engine temperature, a working LSD torque split, and user-adjustable gear ratios on suitable gearboxes.
