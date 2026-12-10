# REDLINE: Built to Risk — Milestone 1

Godot 4.3+ project (GDScript, Mobile renderer). Open `project.godot` in Godot and press Play.

## What's in this milestone
- **Data-driven parts system**: 60+ components across 29 slots for the first car, in `data/parts.json`. 11 fictional brands. New parts and cars need no code (`data/vehicles.json`).
- **First car, Hoshino Kestrel GT 1.6 (1987)**: front-engine, rear-drive, ~960 kg. Arrives worn: the timing belt, dampers, pads, clutch and tyres are tired, and the inspection says so.
- **Engine model** built from parts: displacement, compression, cam profile, airflow bottleneck, injector/fuel-pump capacity, ECU calibration, rev limit set by the weakest part, strength margins, cooling margin, wear.
- **Drivetrain**: real gear and final-drive ratios, clutch capacity (worn clutch slips), shift time, open diff vs LSD.
- **Chassis from parts**: spring rates → ride frequency, damping ratio (worn dampers bounce), lowering → less travel, tyre size → rolling radius and gearing, tyre/rim width → stretch or bulge, wheel offset → track width and poke, rubbing check, rotor/wheel clearance, pad wear → braking.
- **Drivable car** (VehicleBody3D): engine torque through the gearbox to the rear wheels, clutch slip on launch, rev limiter, auto/manual gearbox, speed-sensitive steering, handbrake, aero drag, simple TC/ABS assists.
- **Parts bench**: swap any component and the dyno curve (with a ghost of the previous build), spec sheet, per-gear speeds and the **mechanic's inspection** all update. The car respawns with the new parts.
- **Portrait and landscape** layouts that are actually different: portrait has big button controls, an automatic gearbox, the gauge at the top and a stacked bench; landscape has an analogue steering pad, a handbrake, shift paddles (in manual) and a side-by-side bench. Safe-area margins handle notches, the Dynamic Island and the home indicator.
- **Saves**: checksummed JSON with an atomic write and a backup; it saves automatically when iOS pauses the app.
- **Night test circuit**: a closed fictional venue with a sweeper, a hairpin, a slalom, barriers and street lights.

## Controls
Keyboard: W/S or arrow keys for throttle and brake, A/D to steer, Space for the handbrake, Q/E to shift (manual), R to reset, C for the camera. A gamepad is supported too. Touch controls appear on screen (the mouse emulates touch on desktop).
In automatic, hold the brake at a standstill to engage reverse.

## Try these lessons on the bench
1. Fit the **Vexel 330 cc injectors** on the stock ECU: power drops by about a third, and the inspection explains why. Add the **Redwire ECU** to fix it.
2. Fit **Orochi 280° cams** alone: the torque peak moves up and the low end drops, but the rev limit doesn't change (the springs and ECU still limit it).
3. Fit **15" wheels** but keep the **14" tyres**: the car can't be driven, because the tyres can't be mounted.
4. Fit the **big brake kit** on the steel 14" wheels: it won't clear the calipers.
5. Fit **coilover springs**, the **15x8 ET10 wheels** and **R-Comps**: you get stance, stretch and rubbing warnings, and a pogo warning with the stock dampers.

## Validation
`python3 tools/validate_sim.py` runs a Python mirror of the engine and drivetrain maths against the JSON data. It checks data integrity, plausible stock numbers and that every lesson above happens in the model.

See `DESIGN.md` for the game design and milestone plan, and `STATUS.md` for what has and hasn't been verified.
