# Project status

## Latest: cars, engine bays, dealership, controllers, UI style, realistic drivetrain

### Verified by automated tests (105 checks, `tests/test_runner.tscn`) and the physics validator
- **Line-up:** Kestrel (FR coupé), Mira (FF hatch), Vesper (turbo fastback), Strada (I6 twin-turbo
  sedan). Each is drivable with no critical faults and drives on its own wheels; the validator
  checks power, 0–100 km/h and factory reliability for every car.
- **Powertrain:** idles in gear at a standstill, the auto clutch launches without bogging,
  downshifts blip to match revs (3,600 → 5,100 rpm), and with a manual clutch pedal, dumping the
  clutch stalls the engine and shifting without the clutch grinds (refused). Stock 0–100 km/h is
  9.2 s; turbo Kestrel 7.3 s.
- **Tyres, brakes and anti-roll bars:** cold R-comps grip far less than warm ones, hard braking
  heats the brakes (416 °C) and overheated organic pads fade, and stiffer anti-roll bars measurably
  reduce body roll.
- **Engine bay:** builds for every car; internals appear in x-ray when selected; the hood opens; a
  ported head looks different from stock; worn parts look corroded; the wear check flags them.
- **Dealership and lot:** every model listed, higher tiers locked by reputation, buying on foot at
  the lot spawns the car at the exit, trade-in credit is applied and the old run ends as "Traded in",
  and driving into the marker offers to enter.
- Plus every earlier check: physics, track generation, economy, damage and car loss, a full AI race,
  all screens in both orientations, and saves.

### Verified visually (software-rendered screenshots in `docs/screenshots/`)
Line-up, engine bay with highlight, dealership showroom with the sales panel, race at night, and the
new UI style.

### Not yet verified on real hardware
Xbox controller and Logitech G27 input (the code follows Godot's joypad API, and the wheel wizard
detects axes and buttons, but nothing has been tested on a physical device), touch feel, iPhone
frame rate, audio.

## Known limits / next
| Area | Now | Next |
|---|---|---|
| Wheels | Calibrated axes/buttons, no force feedback (Godot has no FFB API) | FFB via a native plugin (GDExtension) |
| Visual damage | Paint dulls | Dents, hanging bumpers, smoke |
| Alignment | Not adjustable | Camber/toe/caster with visible camber |
| AI | Racing line + speed planning | Overtaking, blocking, personalities |
| Day/dusk | Night only | Time-of-day variants |
| Garage | Engine bay, hood, highlights | Lift, wheel-off suspension view, install animations |
