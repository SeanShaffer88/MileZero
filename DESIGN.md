# MileZero — Design Lock (v0.1)

Scope decision: the **survival meter formulas and consumable items** are locked down first.
They drive the risk-reward tension that every other system (combat pacing, upgrades,
biome difficulty) hangs off. Weapon/cybernetic trees and the full art pipeline build on top.

## Simulation constants

- Fixed tick: `0.1 s`. March speed: `6.0 m/s` (≈ `1.8 km` per 5 simulated minutes at full stats).
- Continuous road: no floors, no loading. Distance `km` is the single source of truth;
  biome = `f(km)`.

## Biomes

| Biome | Range | Enemy HP/DPS | Ambush | Salvage |
|---|---|---|---|---|
| Overgrown Suburbs | 0–5 km | x1.00 | 10% | x1.00 |
| Dense Timber | 5–12 km | x1.35 | 22% | x1.15 |
| Ruined Megacity | 12+ km | x1.80 | 30% | x1.35 |

Enemy HP also scales `+4% / km`.

## Survival meters (per second while marching)

| Meter | Base drain | Low (<25%) effect |
|---|---|---|
| THIRST | 0.12 /s | march speed x0.75 |
| HUNGER | 0.08 /s | march speed x0.9; caps recovery |
| ENERGY | 0.10 /s (net of recharge) | abilities locked below costs |

- **Risk-reward:** any meter (incl. HP) below 25% → salvage/scavenge **x1.5**.
- **Low-stat combat penalties:** thirst <25% halves crit chance; hunger <25% cuts weapon damage 15%.
- **Dodge/evade costs 5 ENERGY** (reflex implant chance, capped 60%); no energy → no evade.

## Bosses & records

- **ROAD TYRANT** boss blocks the road every **5 km** (scaled HP, big salvage payout 150–250).
- Death records `bestKm` and `totalRuns` (persisted).

## Persistence & idle progress

- `serialize`/`deserialize` JSON save (web: localStorage; Android: `user://milezero_save.json`).
- **Offline progress:** `simulateOffline(g, seconds)` re-marches the road while away, capped at **8 h**.

## Consumables

| Item | Effect | Starting stock |
|---|---|---|
| Canteen Water | +35 THIRST | 2 |
| Field Ration | +40 HUNGER | 2 |
| Power Cell | +50 ENERGY | 1 |
| Med-Inject | +45 HP (Stim fallback: 30 ENERGY → +25 HP) | 1 |

`CONSUME` auto-targets the most depleted meter with stock (2 s cooldown).

## Tactical abilities (thumb dock)

- **STIM / HEAL** — medkit, else 30 energy; 8 s cooldown.
- **OVERCLOCK** — 40 energy, x2.5 fire rate for 6 s; 20 s cooldown.
- **CONSUME** — as above.

## Weapons (auto-fire, cadence by gear)

| Weapon | DMG | RPM | Range | Crit | Noise |
|---|---|---|---|---|---|
| Submachine Gun | 9 | 650 | 260 | 8% | 1.00 |
| Hunting Rifle | 55 | 45 | 620 | 25% | 0.60 |
| Suppressed Carbine | 22 | 300 | 380 | 15% | 0.15 |

Noise multiplies ambush pull chance; suppressor upgrade cuts ambush x0.75/level.

## Upgrade trees (salvage cost = base x cost^level)

**Operative & gear:** Weapon Caliber (+12% dmg), Trigger Assembly (+8% rpm), Mag Feed (-10% reload),
Optics (+4% crit, +8% range), Suppressor (-25% ambush), Armor Plating (-8% dmg taken),
Reflex Implant (+5% dodge), Loot Magnet (+30% scavenge radius).

**Survival & logistics:** Canteen/Filter (+25 max thirst, -8% drain), Ration Pack (+25 max hunger,
-8% drain), Power Cell Bank (+25 max energy, +12% recharge), Field Generator (+0.06 energy/s).

## Project layout

- `src/core.js` — Node-testable simulation reference (`npm test`).
- `web/index.html` — instant browser prototype of the portrait 9:16 loop.
- `godot/` — Godot 4.4 project, 1080x1920 portrait, Android export preset
  (`godot/export_presets.cfg`), GDScript port `godot/scripts/core.gd`,
  headless tests: `godot --headless -s res://scripts/sim_test.gd`.
