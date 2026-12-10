# REDLINE: Built to Risk

A car-building street-racing roguelite for PC and iOS, made in Godot 4.3.

![Race](docs/screenshots/race_landscape.png)

## Downloads
Every push to `main` is tested and builds a **Windows .exe** and an **unsigned iOS .ipa**. See
[Releases](https://github.com/chucklefart34/REDLINE/releases). Sideload the .ipa with AltStore,
Sideloadly or similar.

## How it plays
1. **Buy a used car** from the lot. Cheap cars hide expensive problems (check the timing belt).
2. **Garage** (its own screen): repair parts, buy and fit upgrades with before/after numbers, store
   and sell old parts, tune (boost, rev limit, final drive, gear ratios) and read the mechanic's
   inspection.
3. **Race**: pick one of three events (easy / even / stretch). Each one has its own **randomly
   generated night expressway**, a countdown, AI rivals, laps or a point-to-point sprint.
4. **Consequences**: crashes damage the body and whatever's in that corner of the car. Worn timing
   belts snap, unmanaged boost detonates, overheating blows head gaskets, too much torque breaks
   rods. Every race wears tyres, brakes and the engine. The mechanic's report explains it all.
5. **Lose the car and it's gone**, along with everything bolted to it. Reputation and history
   persist and unlock bigger events and better parts. Then it's back to the lot.
6. **Free roam**: cruise a night-time port district whenever you like.

Difficulty: **Standard** (insurance; engines can be rebuilt), **Hardcore** (no insurance, a
destroyed engine ends the run), **Iron Builder** (harsher wear, hidden used-car condition).

## Controls
- Keyboard: W/S or the arrow keys for throttle and brake, A/D to steer, Space for the handbrake, Q/E to shift (manual), R to reset, C for the camera, Esc to pause.
- A gamepad is supported.
- Touch: portrait has big buttons and an automatic gearbox; landscape adds an analogue steering pad, a handbrake and shift buttons.

## Development
- Open `project.godot` in Godot 4.3.
- Tests: `godot --headless --fixed-fps 120 res://tests/test_runner.tscn` (69 checks: physics, turbo,
  thermal, track generation, economy, damage and car loss, a full AI race, every screen, saves).
- Simulation validator: `python3 tools/validate_sim.py`.
- Visual check: `tools/car_photo.tscn` renders the car from four angles. The main scene accepts
  `-- --goto=race --autodrive --shot=out.png` for screenshots.
- Docs: `DESIGN.md` (game design), `docs/ART_DIRECTION.md` (look), `STATUS.md` (what's verified).
