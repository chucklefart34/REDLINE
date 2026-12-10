# Project status

## Latest: visible damage, wheel alignment, garage lift, time of day

### Verified by automated tests (147 checks, `tests/test_runner.tscn`) and the physics validator
- **Visible damage:** a front hit dents the front zone and crushes the nose back. A medium hit
  leaves the bumper hanging and smashes a headlight; a big one knocks the bumper off a moving car
  onto the road and kills both lamps, and the car's headlight beam dims. Tail lights survive a front
  hit. Dents survive save/load, and a body repair straightens them. A holed radiator steams, worn
  pistons smoke under load, and the driven wheels have tyre-smoke emitters.
- **Alignment:** cornering grip peaks near -2.5° camber, and big camber costs braking grip. Stock
  bolts allow ±0.5°, lowering springs pull camber negative by themselves, and coilovers (camber
  plates) unlock the full camber and caster range. Aggressive settings wear tyres faster, and the
  mechanic explains them. The car uses the tuned values, the wheel visuals lean with camber, and the
  brake caliper no longer spins with the wheel (that was a bug).
- **Garage lift:** four suspension corners (hub, strut, spring, anti-roll link, disc, caliper). The
  lift raises the car 1.3 m, the front-left wheel comes off and the disc stays on the hub, fitting
  new springs plays the install animation, and the lift comes back down.
- **Time of day:** dusk has a low orange sun, dawn has mist and mostly dark windows, and night has
  no sun and a lit city. Events are generated at all three times. Dawn air is 13 °C, so tyres start
  cold.
- **Earlier milestones:** line-up, powertrain, tyres/brakes/anti-roll bars, engine bay, dealership,
  physics, track generation, economy, damage and car loss, a full AI race, every screen in both
  orientations, and saves.

### Verified visually (software-rendered screenshots in `docs/screenshots/`)
Dented car with a hanging bumper and broken lamp, wheel-off view on the lift (both orientations),
races at dusk and dawn, dusk free roam, and earlier shots.

### Not yet verified on real hardware
Xbox controller and Logitech G27 input (the code follows Godot's joypad API, and the wheel wizard
detects axes and buttons, but nothing has been tested on a physical device), touch feel, iPhone
frame rate, audio.

## Known limits / next
| Area | Now | Next |
|---|---|---|
| Wheels | Calibrated axes/buttons, no force feedback (Godot has no FFB API) | FFB via a native plugin (GDExtension) |
| Visual damage | Dents, bumpers, lamps, steam/smoke | Scrapes in the paint, cracked glass, doors and hood that won't shut |
| Alignment | Camber/toe/caster | Bent suspension from side impacts that knocks the alignment out |
| AI | Racing line + speed planning | Overtaking, blocking, personalities |
| Time of day | Night, dusk, dawn | Rain, full daylight |
| Garage | Engine bay, hood, lift, wheel off, fit animations | Engine-out view, gearbox and diff on the lift |
