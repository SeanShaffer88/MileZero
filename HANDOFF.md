# MileZero — Handoff Notes

Status: playable prototype, simulation fully tested. Built for Android (Godot 4.4) with a
web reference prototype.

## Done
- **Core sim** (`src/core.js`, mirrored in `godot/scripts/core.gd`): continuous road, 3 biomes,
  auto-combat (SMG/Rifle/Suppressed), THIRST/HUNGER/ENERGY meters with low-stat penalties
  (crit x0.5 when thirst <25%, dmg x0.85 when hunger <25%), energy-cost dodges, x1.5 salvage
  risk multiplier, consumables, Stim/Overclock/Consume abilities, Road Tyrant boss every 5 km,
  dual upgrade trees, JSON save/load, 8 h-capped offline idle progress, best-km records.
- **Tests:** 21 Node tests (`npm test`, all passing) + GDScript headless suite
  (`godot --headless -s res://scripts/sim_test.gd`, 18 tests). CI runs `npm test` on PRs.
- **Web prototype** (`web/index.html`): full 9:16 loop, localStorage saves, offline progress,
  game-over/restart. Serve with `npm run serve`.
- **Godot project** (`godot/`): 1080x1920 portrait, Android export preset, code-built UI
  (top bars incl. HP, road viewport, thumb dock, loadout drawer, game-over overlay),
  `user://` persistence.

## Known gaps / next steps
1. **Art pass:** all rendering is placeholder rects. Needs real pixel-art sprites
   (operative, 4 enemy types, biome tilesets, roadside props) — generate or commission.
2. **Audio:** no sound/music yet (gunfire per weapon, suppressor variant, ambush stingers).
3. **Godot runtime validation:** no Godot binary in the build sandbox; `godot/` scripts are
   authored but not engine-validated. First action in-editor: run the headless sim test,
   then play `scenes/main.tscn`.
4. **Balance tuning:** drain rates, boss HP, and upgrade costs are design-locked but un-tuned
   against real play sessions; use `test/sim.test.mjs` long-run output to adjust.
5. **Meta layer:** no prestige/rebirth loop yet (e.g., "extract and restart with permanent
   salvage bonuses") — natural next system after art.
6. **Android specifics:** export preset is configured but unsigned (needs a keystore);
   verify touch targets and `one_handed` mode on-device.
7. **Crit/recoil polish:** low-hunger currently only cuts damage; design doc mentions recoil
   control — could add spread/rpm penalty instead.

## Key invariants for future work
- `src/core.js` and `godot/scripts/core.gd` must stay behaviorally identical; change one,
  port to the other, keep both test suites green.
- Sim tick is fixed `0.1 s`; all rates are per-second. Distance `km` is the single source
  of truth for biome/difficulty.
