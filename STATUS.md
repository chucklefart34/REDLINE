# Project status — playable loop (Milestones 3–8, first pass)

## Verified by automated tests (69 checks, `tests/test_runner.tscn`)
- **Physics:** settles at ride height, drives forward, upshifts, holds the limiter, 0–100 km/h in 8.1 s
  (stock) and 6.3 s (turbo), 100–0 km/h in about 33 m, steering direction correct, turbo lag
  (0.02 bar after 1 s), coolant heats and cools, open diff vs LSD.
- **Track generation:** circuits and sprints for many seeds, no self-intersection, same seed gives
  the same track.
- **Economy:** buying cars and parts, old parts go to storage, selling, repairs, and destroyed parts
  can only be replaced.
- **Damage:** impacts by zone, post-race wear, a worn timing belt snaps at high rpm and destroys the
  pistons, and a totaled car is permanently lost while reputation and history persist.
- **Race loop:** entry fee, countdown, AI grid, cars race to the finish, results apply prize,
  reputation and wear.
- **UI:** every screen and every garage tab builds in landscape and portrait.
- **Saves:** money, difficulty, car, parts and tune survive save and load with an integrity check.

## Verified visually (software-rendered screenshots in `docs/screenshots/`)
- Night expressway look matching the reference art direction: sodium lamps, light pools, haze, lit
  skyline, barriers and fences, speed blur, analogue gauges.
- Port district free roam, garage workshop and menus.
- Portrait and landscape race HUD.

## Calibrations found by testing
- Godot's default rigid-body damping acted as a parachute, so it's disabled.
- Godot's raycast suspension settles about 1.8× deeper than its documented formula, so stiffness is
  scaled and the wheel visuals are offset. Measured: the tyres sit within 1 mm of the road, and
  lowering springs visibly tuck the tyres.
- `set_anchors_preset` on in-tree nodes keeps a zero size, so `set_anchors_and_offsets_preset` is used.

## Not yet verified on real hardware
Touch feel, iPhone frame rate with 4–6 AI cars and real audio output have only been tested on a
Linux CI box and with software rendering.

## Known simplifications and next steps
| Area | Now | Next |
|---|---|---|
| Cars | One platform (Kestrel) in many builds and colours | More fictional chassis (FF hatch, turbo sedan, AWD) |
| Alignment | Not adjustable | Camber, toe and caster affecting grip and wear; camber shown on the car |
| Visual damage | Paint dulls with body damage | Dents, missing bumpers, smoke |
| Garage | 3D workshop + panels | Lift, hood-open view, install animations |
| AI | Racing line + speed planning, lane offsets | Overtaking, blocking, rival personalities |
| Day/dusk | Night only | Time-of-day variants from the day reference shots |
| Audio | Synthesised engine | Tyre squeal, impacts, ambience |
