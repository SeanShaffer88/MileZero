# MileZero

Portrait-mode (9:16), high-angle pixel-art **idle survival RPG** for Android. A lone
cybernetic merc marches a seamless post-collapse road — auto-combat, scavenging, and
survival meters (thirst / hunger / energy) managed from a one-handed thumb dock.

## Play the prototype

```
npm run serve   # then open http://localhost:8000/web/
```

## Verify the simulation

```
npm test        # Node tests against src/core.js
```

## Android build (Godot 4.4)

Open `godot/` in Godot 4.4+ and export with the **Android** preset
(`godot/export_presets.cfg`) → `builds/MileZero.apk`.
Headless sim tests: `godot --headless -s res://scripts/sim_test.gd`

See [DESIGN.md](DESIGN.md) for the locked survival formulas, consumables, weapons, and
upgrade trees.
