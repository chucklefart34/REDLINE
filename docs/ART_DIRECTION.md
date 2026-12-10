# Art direction

Based on reference shots supplied by the project owner (kept out of the public repo). Every new
scene and asset should match this look.

## Mood
- **Night on Japanese urban expressways and port districts.** Elevated multi-lane roads, wide
  concrete jersey barriers with chain-link fencing on top, rows of tall street lamps receding to a
  vanishing point, utility poles, hedges and trees at ground level, container stacks, gantry cranes,
  parking structures, green overhead gantry signs.
- **Sodium-vapour lighting.** Everything is lit warm orange (≈ #FF9A3D). Light pools on the road
  under each lamp; warm haze near the horizon; the sky itself is close to black.
- **Cinematic grade.** Slightly lifted contrast, mildly desaturated, film-style tonemapping, glow on
  lamps and taillights, radial speed blur at the screen edges when fast.
- A **day variant** exists in the references (blue sky, pale concrete, harsh sun). Planned for later
  milestones as a time-of-day option; night is the default.

## Cars
- Late-80s/early-90s Japanese coupés and sedans: long low hoods, thin pillars, wide red taillight
  bars, slim headlights, rubbing strips, steel or mesh wheels. All designs are **fictional**
  (Hoshino Kestrel etc.), never copies of real models or logos.
- Paint reads orange under sodium light; white cars look amber. Glass is dark and reflective.
- Stance must be visible: ride height, tyre tuck in the arches, wheel poke.

## HUD
- Twin analogue dials bottom-right (landscape), top-centre (portrait): dark faces, mint-green
  glowing numerals (#8CFFD9), white needles, red zone from the real rev limit.
- Minimal text: position / lap / time top-left in warm white.

## Implementation notes (see `scripts/world/art.gd`)
- `Art.night_environment()` — sky, fog, ambient, glow, grade.
- `shaders/road.gdshader` — asphalt + worn lane paint, computed in the shader.
- `shaders/building.gdshader` — world-space window grid, any box becomes a lit building.
- Lamps: emissive heads + painted additive light pools + a pool of 6 real OmniLights that follow the
  camera (`LampLightPool`). Keeps mobile GPUs happy.
- `shaders/speed_blur.gdshader` — 6-tap radial blur + vignette (off by default on mobile).
