# Project status

## Latest: rivals, rain, damage depth, progression, Wangan free roam, phone polish

### Verified by automated tests (234 checks, `tests/test_runner.tscn`) and the physics validator
- **Rivals:** the AI goes for overtakes (committing to a side, switching if blocked), gets past a
  slower car, defends (never once you're alongside), and makes mistakes under pressure; nervous
  drivers crack far more than steady ones. Named rivals line up with their personality, remember
  results, talk, call you out for pink slips (win: keep their car or sell it; lose: they drive off
  in yours, no insurance), and everything is saved.
- **Rain:** street tyres keep about 78% of their grip in the wet and R-comps 55%; bald tyres are
  worse and aquaplane at speed. Braking from 97 km/h takes 39 m dry and 55 m wet. Rain falls, the
  road is soaked, wipers sweep, the pause menu toggles it, and about a quarter of events are wet.
- **Damage depth:** a side hit bends that corner's arm. The wheel visibly toes out, the car wanders
  toward the bent side with hands off the wheel, the mechanic flags it, tyre wear goes up, and a
  body shop straightens it. Also checked: paint scrapes on the dents, cracked windscreen, popped
  hood, a missing mirror, panel-work pricing, and save/load.
- **Progression:** the KG25 swap puts an I6 in a Kestrel (107 → 170 hp, held back by the stock
  exhaust and the lack of an intercooler, which the shop card says), the stock gearbox becomes the
  weak link, the shop switches to the new engine's parts, and the swapped car drives. The front-drive
  Mira can't take a swap. Rain tyres hold on in the wet. There are five tiers, legend rivals bring
  300+ hp, and the Midnight Crown unlocks, runs three rounds and crowns you on points.
- **Free roam:** the 2.4 km Wangan loop. An AI-driven car climbs the real on-ramp and merges onto
  the expressway. Medals pay once, cruisers can be challenged and beaten for the wager, and
  deliveries add cargo weight, pay out less per knock and unload.
- **Phone:** quality presets apply live (render scale, MSAA, shadows, lamp lights), the battery
  saver caps at 30 fps, and the touch layouts cover tilt (no on-screen steering), buttons,
  left-handed and size.

### Verified visually (software-rendered screenshots in `docs/screenshots/`)
Rival name tag and start-line trash talk, rain at night and dusk, scrapes, cracked glass and popped
hood, events screen with the Crown card, on-ramp and Wangan loop with a cruiser challenge prompt,
and settings on a phone-shaped screen.

### Not yet verified on real hardware
Xbox controller and Logitech G27 input (the code follows Godot's joypad API, and the wheel wizard
detects axes and buttons, but nothing has been tested on a physical device), touch feel, iPhone
frame rate, audio, tilt steering feel and haptics (both need a real phone).

## Known limits / next
| Area | Now | Next |
|---|---|---|
| Wheels | Calibrated axes/buttons, no force feedback (Godot has no FFB API) | FFB via a native plugin (GDExtension) |
| Visual damage | Dents, bumpers, lamps, steam/smoke | Scrapes in the paint, cracked glass, doors and hood that won't shut |
| Alignment | Camber/toe/caster | Bent suspension from side impacts that knocks the alignment out |
| AI | Racecraft, personalities, named rivals | Slipstreaming, team tactics in the Crown |
| Time of day | Night, dusk, dawn, rain | Full daylight, drying line after rain |
| Garage | Engine bay, hood, lift, wheel off, fit animations | Engine-out view, gearbox and diff on the lift |
