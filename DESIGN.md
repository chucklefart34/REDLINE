# REDLINE: BUILT TO RISK — Core Design

## Pillars
1. **The garage is the emotional centre.** Every car is a set of real components, not a level number.
2. **Mechanical knowledge is the reward.** The game explains *why* a part matters, in plain language, through a mechanic's inspection.
3. **Compromise, never free upgrades.** Every gain costs money, reliability, drivability, weight or tyre life.
4. **The racing is the risk.** Short (2–5 min) events in closed, fictional venues. Losing a car means losing the investment.
5. **Knowledge persists, cars don't.** Reputation, blueprints, garage facilities and the player's own understanding survive a lost build.

## Core loop
BUY → DISASSEMBLE → BUILD → MODIFY → TUNE → RACE → EARN → UPGRADE → RISK EVERYTHING

## Game structure (as built)
Menu → **Garage** (separate screen: repair, shop, storage, tune, inspect) → **Race** (pick one of three
events, each with a freshly generated night expressway; countdown, AI grid, laps or sprint) →
**Results + mechanic's report** → back to the garage. **Free roam** in the port district at any time.
Losing the car sends you to the **used car lot** for the next run.

## Run structure (roguelite)
- A **run** = one car's life. It starts at purchase and ends when the car is sold, parted out, or destroyed.
- **Meta-progression** (persists): reputation tier, unlocked markets/venues, part blueprints (cheaper/rarer parts appear), garage upgrades (lift, engine stand, dyno, tyre machine), mechanic skill notes ("codex" of faults you've diagnosed).
- **Run variables** (random): used-car market, part availability and condition, event board, rival encounters, garage deals, hidden faults in used parts.
- **Failure ladder:** minor issue → repairable damage → major engine/transmission/suspension damage → catastrophic failure → total loss. Severity is driven by the simulation (stress, heat, wear, impact energy), not dice alone.
- **Difficulty:** Standard (insurance payouts, salvage most parts), Hardcore (permanent loss, harsher prices), Iron Builder (one save slot, hidden faults, no insurance).

## Simulation model (first pass, implemented in Milestone 1)
Engine torque is computed from the installed parts every time the build changes:

```
torque(rpm) = displacement × 98 Nm/L × VE(rpm, cam) × efficiency(compression) × condition × fuel calibration
power is then soft-capped by the airflow of the most restrictive part (head, intake, throttle, header, exhaust)
and by the fuel system (injectors × cylinders, fuel pump).
rev limit = lowest of: ECU, camshaft, valve springs, rods, crank, timing, oil pump.
```

This produces the right *lessons*: bolt-ons give small gains until the cam and head move the peak; a big cam loses low end; bigger injectors on a stock ECU run rich and lose power; the rev limit is set by your weakest valvetrain part; extra torque eats into block/rod strength margins; extra power raises the heat the radiator must reject.

Drivetrain: gear × final-drive ratio converts engine torque to wheel force (with efficiency losses and clutch capacity); the same ratios give the speed in each gear, so gearing directly trades acceleration against top speed.

Chassis: spring rate (N/mm) → ride frequency; damping ratio → body control; lowering → less suspension travel and possible rubbing; tyre size → rolling radius (gearing changes!), grip and weight; wheel diameter must match tyre bead and clear the brake rotor.

## First playable car — Hoshino Kestrel GT 1.6 (1987)
Fictional late-80s front-engine, rear-wheel-drive hatch coupé. Light (~960 kg), modest power (~110 hp), playful and honest — the perfect car to learn on.
- Engine: Hoshino HK16, 1.587 L inline-four, DOHC 16v, 9.4:1, belt-driven cam (interference engine).
- Gearbox: 5-speed manual, open differential, 4.30 final drive.
- Arrives worn: tired timing belt, old dampers, glazed pads — the inspection tells you so.

## Fictional brands
Hoshino (OEM) · Takuma Works (drivetrain) · Kinetic Forge (forged internals, wheels) · Orochi Tuning (cams) · Sakai Flow (intake/exhaust) · Vexel Fuel Systems · Redwire Electronics (ECUs) · Polar Cool (cooling) · Ironbridge (brakes) · Gripline Tyres · Stance Lab (wheels, suspension)

## Architecture
Data-driven: parts and vehicles live in `data/*.json`. New parts and cars need no code.

| System | File | Status |
|---|---|---|
| PartsDatabase | scripts/autoload/parts_database.gd | M1 ✔ |
| VehicleBuild (component ownership/installation) | scripts/vehicle/vehicle_build.gd | M1 ✔ |
| EngineModel | scripts/vehicle/engine_model.gd | M1 ✔ |
| DrivetrainModel | scripts/vehicle/drivetrain_model.gd | M1 ✔ |
| VehicleSpec (+ fitment + inspection notes) | scripts/vehicle/vehicle_spec.gd | M1 ✔ |
| CarController (VehiclePhysics) | scripts/vehicle/car_controller.gd | M1 ✔ |
| UIManager (orientation, safe areas) | scripts/autoload/ui_manager.gd | M1 ✔ |
| SaveManager (checksummed saves, iOS pause) | scripts/autoload/save_manager.gd | M1 ✔ |
| GarageManager / 3D garage | — | M4 |
| EconomyManager, RogueliteManager | — | M7 |
| RaceManager, damage | — | M6 |

## Milestones
1. Project + vehicle prototype ✔
2. Modular engine & transmission ✔ (turbo/supercharger, boost, knock, temperature, LSD)
3. Suspension, wheels, tyres, stance (camber/toe/caster, offsets, stretch, visual fitment)
4. 3D garage: lift, hood, install/remove with time and tools
5. Tuning (ECU maps, gear ratios, alignment) + full mechanic inspection
6. Racing events + damage model ✔ (first pass)
7. Economy, used market, permanent loss, difficulty modes ✔ (first pass)
8. Full separate portrait/landscape interfaces ✔ (first pass)
9. Progression, content, audio, visual polish
10. Optimisation and iOS export
