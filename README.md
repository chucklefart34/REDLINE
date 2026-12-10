# REDLINE: Built to Risk

A car-building street-racing roguelite for PC and iOS, made in Godot 4.3.

![Race](docs/screenshots/race_landscape.png)

## Downloads
Every push to `main` is tested and builds a **Windows .exe** and an **unsigned iOS .ipa**. See
[Releases](https://github.com/chucklefart34/REDLINE/releases). Sideload the .ipa with AltStore,
Sideloadly or similar.

![Line-up](docs/screenshots/car_lineup.png)

## Cars
| Car | Layout | Engine | Stock | Where |
|---|---|---|---|---|
| Hoshino Kestrel GT 1.6 (1987) | FR notchback | 1.6 I4 twin-cam | ~108 hp | Used lot / dealer |
| Hoshino Mira SR (1989) | FF hatch | 1.6 I4 twin-cam | ~111 hp | Used lot / dealer |
| Akira Vesper RS Turbo (1991) | FR fastback, pop-ups | 2.0 I4 turbo | ~193 hp | Dealer (150 rep), rough ones at the used lot |
| Kurogane Strada GT-T (1993) | FR sedan | 2.5 I6 twin-turbo | ~262 hp | Dealer (300 rep) |

## How it plays
1. **Drive to buy cars.** In free roam, pull into Honest Kenji's Used Cars (cheap project cars) or
   Bayside Motors (clean cars, trade-ins, models unlock with reputation). No car? You start on foot
   at the used lot.
2. **Garage** (its own screen): open the hood and see every part in a detailed engine bay. Worn
   parts look corroded, upgrades look different, and the ◉ button flies the camera to a part (internals
   show in x-ray). Put the car on the **scissor lift** and take a **wheel off** to see the spring,
   damper, disc and caliper. New parts drop into place with a fit animation. Repair, buy and fit
   upgrades with before/after numbers, store and sell old parts, and read the mechanic's inspection.
3. **Engine swaps**: drop the Vesper's AK20 turbo four or the Strada's KG25 twin-turbo six into
   another rear-drive chassis (Shop → Engine swap). The used engine comes with its ECU and turbos;
   the gearbox, clutch, exhaust and cooling don't, and they become the weak links. Late-career parts
   include big single-turbo kits, a ball-bearing turbo, 550 cc injectors and rain tyres.
3b. **Tune**: boost, rev limit, final drive and gear ratios (with the right parts), plus **wheel
   alignment**: camber, toe and caster. Camber visibly tilts the wheels; about -2.5° is the
   cornering sweet spot, and more costs braking grip and eats the inside edges of the tyres. Lowering
   pulls camber in by itself; stock bolts only adjust ±0.5°, and coilovers with camber plates unlock
   the full range.
4. **Rivals**: the AI overtakes (commits to a side, tries the other if you shut the door), defends
   its line, and makes mistakes under pressure: brakes too late, lifts, twitches. Drivers are clean,
   dirty (they lean on you), nervous (they crack when you sit on their bumper) or steady. Five
   **named rivals** recur across runs, remember your record, talk before and after, climb tiers with
   you, and once the heat is high enough they call you out for a **pink slip**: winner takes the
   loser's car, no insurance. Lose and they'll race you in your old car.
5. **Race**: pick one of three events (easy / even / stretch). Each one has its own **randomly
   generated expressway** at **night, dusk or dawn** (dawn is cold: tyres take longer to come in),
   dry or in the **rain**: wet tarmac with puddles, spray and wipers, about 40% longer braking,
   R-compounds turn into skates, and bald tyres aquaplane at speed,
   with a countdown, AI rivals, and laps or a point-to-point sprint.
6. **Consequences you can see**: crashes **dent the panels** where you hit, bumpers **hang off and
   then fall on the road**, lamps smash (and light less), paint scrapes through
   to bare metal, the windscreen cracks, mirrors get knocked off, and a crumpled nose pops the hood
   so it buffets at speed. Side hits **bend the suspension**: the wheel visibly toes out, the car
   pulls to that side and eats the tyre until a body shop straightens it. A holed radiator **steams**, worn pistons
   **smoke**, and spinning or locked tyres smoke. Underneath, crashes damage whatever's in that corner
   of the car. Worn timing belts snap, unmanaged boost detonates, overheating blows head gaskets, too
   much torque breaks rods, and every race wears tyres, brakes and the engine. The mechanic's report
   explains it all. A body repair straightens the panels.
7. **Career**: five tiers from Night Meet to Shutoko Legends. Reach 750 reputation and beat every
   named rival at least once to unlock **the Midnight Crown**: a three-round points series against
   Gen "The Foreman" Kurosawa for a $45,000 prize and the title. Lose the car mid-series and it's over.
8. **Lose the car and it's gone**, along with everything bolted to it. Reputation and history
   persist and unlock bigger events and better parts. Then it's back to the lot.
9. **Free roam**: cruise the port district, or take the on-ramp up onto the **Wangan loop**, a
   2.4 km elevated expressway. Cross its start gantry for a **time trial** (bronze/silver/gold pay
   once, best lap kept). Cars cruise the loop: pull up to one and press Interact to **race it**
   for a $400 wager, first to 3 km. Pick up **delivery jobs** at Port Freight: heavy cargo, a
   clock, and every knock cuts your fee. The pause menu switches it between
   night, dusk and dawn, and turns the rain on or off.

Difficulty: **Standard** (insurance; engines can be rebuilt), **Hardcore** (no insurance, a
destroyed engine ends the run), **Iron Builder** (harsher wear, hidden used-car condition).

## Phone settings
Settings → Graphics & phone: quality presets (Low/Medium/High: render scale, anti-aliasing, sun
shadows, number of real street-lamp lights, rain density; phones default to Medium), a 30 fps
battery saver (phones cap at 60), and haptic taps on impacts and gear changes. Touch controls:
steering by buttons, drag slider or **tilting the phone** (with invert), a left-handed mirrored
layout, and adjustable control size and opacity.

## Controls
- **Keyboard:** W/S throttle and brake, A/D steer, Space handbrake, Q/E shift, F enter, R reset, C camera, Esc pause.
- **Xbox controller:** RT/LT pedals, left stick steering (with a response curve), RB/LB shift, A handbrake, X enter, Y camera, View reset, Menu pause and B back. Rumble on wheelspin, the limiter and crashes. Menus are fully navigable with the D-pad or stick.
- **Logitech G27 (and other wheels):** Settings → Controls → *Calibrate wheel*. The wizard detects the steering axis, all three pedals, the paddles and the H-shifter. Steering is absolute through a 15:1 rack with adjustable rotation (default 900°). With the clutch pedal on, the clutch is fully manual, so you can stall and grind gears. There's no force feedback, because Godot has no FFB API for wheels.
- **Touch:** portrait has big buttons and an automatic gearbox; landscape adds an analogue steering pad, a handbrake and shift buttons.

## Development
- Open `project.godot` in Godot 4.3.
- Tests: `godot --headless --fixed-fps 120 res://tests/test_runner.tscn` (105 checks: physics, turbo,
  thermal, track generation, economy, damage and car loss, a full AI race, every screen, saves).
- Simulation validator: `python3 tools/validate_sim.py`.
- Parts for the new cars are generated by `tools/gen_parts.py` (engine families + platforms).
- Visual check: `tools/car_photo.tscn` renders every car from four angles, including the engine bay. The main scene accepts
  `-- --goto=race --autodrive --shot=out.png` for screenshots.
- Docs: `DESIGN.md` (game design), `docs/ART_DIRECTION.md` (look), `STATUS.md` (what's verified).

## Credits
Typeface: Barlow Condensed by Jeremy Tribby, SIL Open Font License (`assets/fonts/OFL.txt`).
