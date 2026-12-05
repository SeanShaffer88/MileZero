class_name MileZeroCore
extends RefCounted
## MileZero simulation core — GDScript port of src/core.js (the Node-tested reference).

const TICK := 0.1
const BASE_SPEED := 6.0

const BIOMES := [
	{ "id": "suburbs", "name": "OVERGROWN SUBURBS", "from": 0.0, "to": 5.0, "enemy_mul": 1.0, "ambush": 0.10, "salvage_mul": 1.0 },
	{ "id": "timber", "name": "DENSE TIMBER", "from": 5.0, "to": 12.0, "enemy_mul": 1.35, "ambush": 0.22, "salvage_mul": 1.15 },
	{ "id": "megacity", "name": "RUINED MEGACITY", "from": 12.0, "to": INF, "enemy_mul": 1.8, "ambush": 0.30, "salvage_mul": 1.35 },
]

const WEAPONS := {
	"smg": { "name": "SUBMACHINE GUN", "dmg": 9.0, "rpm": 650.0, "range": 260.0, "crit": 0.08, "noise": 1.0, "swap_time": 1.2 },
	"rifle": { "name": "HUNTING RIFLE", "dmg": 55.0, "rpm": 45.0, "range": 620.0, "crit": 0.25, "noise": 0.6, "swap_time": 1.8 },
	"suppressed": { "name": "SUPPRESSED CARBINE", "dmg": 22.0, "rpm": 300.0, "range": 380.0, "crit": 0.15, "noise": 0.15, "swap_time": 1.5 },
}

const ENEMY_TYPES := {
	"scav": { "name": "Road Scav", "hp": 40.0, "dps": 3.0, "speed": 3.2, "salvage": [6, 12] },
	"raider": { "name": "Raider Patrol", "hp": 90.0, "dps": 6.5, "speed": 4.0, "salvage": [12, 22] },
	"brute": { "name": "Armored Brute", "hp": 260.0, "dps": 12.0, "speed": 2.2, "salvage": [30, 55] },
	"boss": { "name": "ROAD TYRANT", "hp": 1500.0, "dps": 18.0, "speed": 1.5, "salvage": [150, 250], "boss": true },
}

const BOSS_EVERY_KM := 5.0
const OFFLINE_CAP_S := 8 * 3600

const CONSUMABLES := {
	"water": { "name": "CANTEEN WATER", "thirst": 35.0 },
	"ration": { "name": "FIELD RATION", "hunger": 40.0 },
	"cell": { "name": "POWER CELL", "energy": 50.0 },
	"medkit": { "name": "MED-INJECT", "hp": 45.0 },
}

const UPGRADES := {
	"damage": { "tree": "operative", "name": "WEAPON CALIBER", "max": 10, "base_cost": 40, "cost_mul": 1.6 },
	"firerate": { "tree": "operative", "name": "TRIGGER ASSEMBLY", "max": 8, "base_cost": 50, "cost_mul": 1.65 },
	"reload": { "tree": "operative", "name": "MAG FEED", "max": 6, "base_cost": 45, "cost_mul": 1.6 },
	"optics": { "tree": "operative", "name": "OPTICS", "max": 6, "base_cost": 60, "cost_mul": 1.7 },
	"suppressor": { "tree": "operative", "name": "SUPPRESSOR", "max": 3, "base_cost": 80, "cost_mul": 1.9 },
	"armor": { "tree": "operative", "name": "ARMOR PLATING", "max": 8, "base_cost": 55, "cost_mul": 1.65 },
	"reflex": { "tree": "operative", "name": "REFLEX IMPLANT", "max": 8, "base_cost": 55, "cost_mul": 1.65 },
	"magnet": { "tree": "operative", "name": "LOOT MAGNET", "max": 6, "base_cost": 40, "cost_mul": 1.6 },
	"canteen": { "tree": "survival", "name": "CANTEEN / FILTER", "max": 8, "base_cost": 35, "cost_mul": 1.55 },
	"rationpack": { "tree": "survival", "name": "RATION PACK", "max": 8, "base_cost": 35, "cost_mul": 1.55 },
	"battery": { "tree": "survival", "name": "POWER CELL BANK", "max": 8, "base_cost": 45, "cost_mul": 1.6 },
	"generator": { "tree": "survival", "name": "FIELD GENERATOR", "max": 6, "base_cost": 70, "cost_mul": 1.75 },
}

const THIRST_DRAIN := 0.12
const HUNGER_DRAIN := 0.08
const ENERGY_DRAIN := 0.10


static func create_game() -> Dictionary:
	return {
		"records": { "best_km": 0.0, "total_runs": 0 }, "last_boss_tier": 0,
		"t": 0.0, "km": 0.0, "running": true, "game_over": false,
		"op": { "hp": 100.0, "max_hp": 100.0, "thirst": 100.0, "max_thirst": 100.0, "hunger": 100.0, "max_hunger": 100.0, "energy": 100.0, "max_energy": 100.0 },
		"weapon_id": "smg",
		"inventory": { "water": 2, "ration": 2, "cell": 1, "medkit": 1 },
		"salvage": 0, "upgrades": {},
		"enemies": [], "pickups": [], "spawn_cursor": 120.0,
		"kill_count": 0, "log": [],
		"cooldowns": { "stim": 0.0, "overclock": 0.0, "consume": 0.0 },
		"overclock_until": 0.0, "fire_acc": 0.0,
		"stats": { "shots": 0, "kills": 0, "dmg_dealt": 0.0, "dmg_taken": 0.0, "scavenged": 0 },
	}


static func biome_at(km: float) -> Dictionary:
	for b in BIOMES:
		if km >= b["from"] and km < b["to"]:
			return b
	return BIOMES[-1]


static func up_level(g: Dictionary, id: String) -> int:
	return g["upgrades"].get(id, 0)


static func derived(g: Dictionary) -> Dictionary:
	var w: Dictionary = WEAPONS[g["weapon_id"]]
	var max_thirst := 100.0 + 25.0 * up_level(g, "canteen")
	var max_hunger := 100.0 + 25.0 * up_level(g, "rationpack")
	var o: Dictionary = g["op"]
	var thirst_ratio: float = o["thirst"] / max_thirst if max_thirst > 0.0 else 1.0
	var hunger_ratio: float = o["hunger"] / max_hunger if max_hunger > 0.0 else 1.0
	var d := {
		"w": w,
		"dmg_mul": (1.0 + 0.12 * up_level(g, "damage")) * (0.85 if hunger_ratio < 0.25 else 1.0),
		"rpm_mul": 1.0 + 0.08 * up_level(g, "firerate"),
		"crit": (w["crit"] + 0.04 * up_level(g, "optics")) * (0.5 if thirst_ratio < 0.25 else 1.0),
		"range": w["range"] * (1.0 + 0.08 * up_level(g, "optics")),
		"noise": w["noise"] * pow(0.75, up_level(g, "suppressor")),
		"armor_mul": maxf(0.2, 1.0 - 0.08 * up_level(g, "armor")),
		"dodge": minf(0.6, 0.05 * up_level(g, "reflex")),
		"magnet_mul": 1.0 + 0.30 * up_level(g, "magnet"),
		"max_thirst": max_thirst,
		"max_hunger": max_hunger,
		"max_energy": 100.0 + 25.0 * up_level(g, "battery"),
		"thirst_drain_mul": pow(0.92, up_level(g, "canteen")),
		"hunger_drain_mul": pow(0.92, up_level(g, "rationpack")),
		"recharge_mul": 1.0 + 0.12 * up_level(g, "battery"),
		"passive_energy": 0.06 * up_level(g, "generator"),
		"overclock": 2.5 if g["t"] < g["overclock_until"] else 1.0,
	}
	return d


static func risk_multiplier(g: Dictionary) -> float:
	var o: Dictionary = g["op"]
	var low := o["thirst"] / o["max_thirst"] < 0.25 or o["hunger"] / o["max_hunger"] < 0.25 \
		or o["energy"] / o["max_energy"] < 0.25 or o["hp"] / o["max_hp"] < 0.25
	return 1.5 if low else 1.0


static func move_speed(g: Dictionary) -> float:
	var o: Dictionary = g["op"]
	var s := BASE_SPEED
	if o["thirst"] / o["max_thirst"] < 0.25: s *= 0.75
	if o["hunger"] / o["max_hunger"] < 0.25: s *= 0.9
	return s


static func _pick_enemy_type(g: Dictionary) -> String:
	var b := biome_at(g["km"])
	var roll := randf()
	if b["id"] == "suburbs": return "scav" if roll < 0.8 else "raider"
	if b["id"] == "timber": return "scav" if roll < 0.5 else ("raider" if roll < 0.9 else "brute")
	return "raider" if roll < 0.35 else ("brute" if roll < 0.8 else "scav")


static func spawn_ahead(g: Dictionary) -> void:
	var d := derived(g)
	var b := biome_at(g["km"])
	var type := _pick_enemy_type(g)
	var base: Dictionary = ENEMY_TYPES[type]
	var hp := base["hp"] * b["enemy_mul"] * (1.0 + g["km"] * 0.04)
	var ambush_chance: float = b["ambush"] * (1.0 - 0.25 * up_level(g, "suppressor")) * d["noise"]
	var dist: float = g["spawn_cursor"] + 40.0 + randf() * 120.0
	g["enemies"].append({ "type": type, "hp": hp, "max_hp": hp, "dist": dist, "dps": base["dps"] * b["enemy_mul"], "speed": base["speed"], "alive": true })
	var boss_tier := int(floor(g["km"] / BOSS_EVERY_KM))
	if boss_tier > g.get("last_boss_tier", 0):
		g["last_boss_tier"] = boss_tier
		var bhp: float = ENEMY_TYPES["boss"]["hp"] * b["enemy_mul"] * (1.0 + g["km"] * 0.04)
		g["enemies"].append({ "type": "boss", "hp": bhp, "max_hp": bhp, "dist": dist + 200.0, "dps": ENEMY_TYPES["boss"]["dps"] * b["enemy_mul"], "speed": ENEMY_TYPES["boss"]["speed"], "alive": true })
		g["log"].append("!! ROAD TYRANT blocks the road !!")
	if randf() < ambush_chance * 0.5:
		var hp2: float = 90.0 * b["enemy_mul"]
		g["enemies"].append({ "type": "raider", "hp": hp2, "max_hp": hp2, "dist": dist + 15.0 + randf() * 40.0, "dps": 6.5, "speed": 4.0, "alive": true })
	g["spawn_cursor"] = dist + 60.0 + randf() * 140.0


static func spawn_pickup(g: Dictionary) -> void:
	var roll := randf()
	var kind := "salvage"
	if roll >= 0.34 and roll < 0.58: kind = "water"
	elif roll >= 0.58 and roll < 0.80: kind = "ration"
	elif roll >= 0.80 and roll < 0.92: kind = "cell"
	elif roll >= 0.92: kind = "medkit"
	var value := 4 + randi() % 10 if kind == "salvage" else 1
	g["pickups"].append({ "kind": kind, "dist": g["spawn_cursor"] + 30.0 + randf() * 90.0, "value": value })


static func combat_tick(g: Dictionary, dt: float) -> void:
	var d := derived(g)
	var speed := move_speed(g)
	for e in g["enemies"]:
		if e["alive"]: e["dist"] -= (speed - e["speed"]) * dt
	var in_range := []
	for e in g["enemies"]:
		if e["alive"] and e["dist"] <= d["range"] and e["dist"] > -40.0:
			in_range.append(e)
	in_range.sort_custom(func(a, b): return a["dist"] < b["dist"])
	var target: Dictionary = in_range[0] if in_range.size() > 0 else {}
	g["fire_acc"] += dt * (d["w"]["rpm"] / 60.0) * d["rpm_mul"] * d["overclock"]
	while g["fire_acc"] >= 1.0 and not target.is_empty():
		g["fire_acc"] -= 1.0
		g["stats"]["shots"] += 1
		var crit := randf() < d["crit"]
		var dmg: float = d["w"]["dmg"] * d["dmg_mul"] * (2.0 if crit else 1.0)
		target["hp"] -= dmg
		g["stats"]["dmg_dealt"] += dmg
		if target["hp"] <= 0.0 and target["alive"]:
			target["alive"] = false
			g["kill_count"] += 1
			g["stats"]["kills"] += 1
			var t: Dictionary = ENEMY_TYPES[target["type"]]
			var sal: float = t["salvage"][0] + randf() * (t["salvage"][1] - t["salvage"][0])
			var gain := int(round(sal * risk_multiplier(g) * biome_at(g["km"])["salvage_mul"]))
			g["salvage"] += gain
			g["log"].append("Downed %s +%d salvage" % [t["name"], gain])
	for e in g["enemies"]:
		if not e["alive"] or e["dist"] > 8.0: continue
		if randf() < d["dodge"] and g["op"]["energy"] >= 5.0:
			g["op"]["energy"] = maxf(0.0, g["op"]["energy"] - 5.0)
			g["log"].append("Dodged!")
			continue
		var dmg: float = e["dps"] * d["armor_mul"] * dt
		g["op"]["hp"] -= dmg
		g["stats"]["dmg_taken"] += dmg
	g["enemies"] = g["enemies"].filter(func(e): return e["alive"] and e["dist"] > -60.0)
	if g["op"]["hp"] <= 0.0:
		g["op"]["hp"] = 0.0
		g["game_over"] = true
		g["running"] = false
		g["records"]["best_km"] = maxf(g["records"].get("best_km", 0.0), g["km"])
		g["records"]["total_runs"] = g["records"].get("total_runs", 0) + 1


static func scavenge_tick(g: Dictionary, dt: float) -> void:
	var d := derived(g)
	var speed := move_speed(g)
	var radius := 6.0 * d["magnet_mul"]
	for p in g["pickups"]: p["dist"] -= speed * dt
	var got := g["pickups"].filter(func(p): return p["dist"] <= radius and p["dist"] > -10.0)
	g["pickups"] = g["pickups"].filter(func(p): return not (p["dist"] <= radius and p["dist"] > -10.0))
	for p in got:
		g["stats"]["scavenged"] += 1
		if p["kind"] == "salvage": g["salvage"] += p["value"]
		else: g["inventory"][p["kind"]] = g["inventory"].get(p["kind"], 0) + 1
		g["log"].append("Scavenged %s" % ("%d salvage" % p["value"] if p["kind"] == "salvage" else p["kind"]))


static func use_stim(g: Dictionary) -> bool:
	if g["cooldowns"]["stim"] > 0.0 or g["game_over"]: return false
	var o: Dictionary = g["op"]
	if g["inventory"]["medkit"] > 0:
		g["inventory"]["medkit"] -= 1
		o["hp"] = clampf(o["hp"] + CONSUMABLES["medkit"]["hp"], 0.0, o["max_hp"])
	elif o["energy"] >= 30.0:
		o["energy"] -= 30.0
		o["hp"] = clampf(o["hp"] + 25.0, 0.0, o["max_hp"])
	else:
		return false
	g["cooldowns"]["stim"] = 8.0
	g["log"].append("Med-inject administered")
	return true


static func use_overclock(g: Dictionary) -> bool:
	if g["cooldowns"]["overclock"] > 0.0 or g["game_over"]: return false
	if g["op"]["energy"] < 40.0: return false
	g["op"]["energy"] -= 40.0
	g["overclock_until"] = g["t"] + 6.0
	g["cooldowns"]["overclock"] = 20.0
	g["log"].append("OVERCLOCK ENGAGED")
	return true


static func use_consume(g: Dictionary) -> bool:
	if g["cooldowns"]["consume"] > 0.0 or g["game_over"]: return false
	var o: Dictionary = g["op"]
	var d := derived(g)
	var options := []
	if g["inventory"]["water"] > 0 and o["thirst"] < d["max_thirst"] - 1.0:
		options.append({ "kind": "water", "ratio": o["thirst"] / d["max_thirst"], "add": CONSUMABLES["water"]["thirst"] })
	if g["inventory"]["ration"] > 0 and o["hunger"] < d["max_hunger"] - 1.0:
		options.append({ "kind": "ration", "ratio": o["hunger"] / d["max_hunger"], "add": CONSUMABLES["ration"]["hunger"] })
	if g["inventory"]["cell"] > 0 and o["energy"] < d["max_energy"] - 1.0:
		options.append({ "kind": "cell", "ratio": o["energy"] / d["max_energy"], "add": CONSUMABLES["cell"]["energy"] })
	if options.is_empty(): return false
	options.sort_custom(func(a, b): return a["ratio"] < b["ratio"])
	var pick: Dictionary = options[0]
	g["inventory"][pick["kind"]] -= 1
	match pick["kind"]:
		"water": o["thirst"] = clampf(o["thirst"] + pick["add"], 0.0, d["max_thirst"])
		"ration": o["hunger"] = clampf(o["hunger"] + pick["add"], 0.0, d["max_hunger"])
		"cell": o["energy"] = clampf(o["energy"] + pick["add"], 0.0, d["max_energy"])
	g["cooldowns"]["consume"] = 2.0
	return true


static func swap_weapon(g: Dictionary, id: String) -> bool:
	if not WEAPONS.has(id) or id == g["weapon_id"] or g["game_over"]: return false
	g["weapon_id"] = id
	g["log"].append("Swapped to %s" % WEAPONS[id]["name"])
	return true


static func upgrade_cost(id: String, lvl: int) -> int:
	var u: Dictionary = UPGRADES[id]
	return int(round(u["base_cost"] * pow(u["cost_mul"], lvl)))


static func buy_upgrade(g: Dictionary, id: String) -> bool:
	if not UPGRADES.has(id): return false
	var lvl := up_level(g, id)
	if lvl >= UPGRADES[id]["max"]: return false
	var cost := upgrade_cost(id, lvl)
	if g["salvage"] < cost: return false
	g["salvage"] -= cost
	g["upgrades"][id] = lvl + 1
	g["log"].append("%s -> lv%d" % [UPGRADES[id]["name"], lvl + 1])
	return true


static func step(g: Dictionary, dt: float = TICK) -> Dictionary:
	if not g["running"]: return g
	g["t"] += dt
	for k in g["cooldowns"]: g["cooldowns"][k] = maxf(0.0, g["cooldowns"][k] - dt)
	var d := derived(g)
	var o: Dictionary = g["op"]
	o["thirst"] = clampf(o["thirst"] - THIRST_DRAIN * d["thirst_drain_mul"] * dt, 0.0, d["max_thirst"])
	o["hunger"] = clampf(o["hunger"] - HUNGER_DRAIN * d["hunger_drain_mul"] * dt, 0.0, d["max_hunger"])
	o["energy"] = clampf(o["energy"] - ENERGY_DRAIN * dt, 0.0, d["max_energy"])
	o["energy"] = clampf(o["energy"] + d["passive_energy"] * d["recharge_mul"] * dt, 0.0, d["max_energy"])
	g["km"] += (move_speed(g) * dt) / 1000.0
	while g["spawn_cursor"] < g["km"] * 1000.0 + 900.0:
		spawn_ahead(g)
		if randf() < 0.7: spawn_pickup(g)
	combat_tick(g, dt)
	scavenge_tick(g, dt)
	if g["log"].size() > 30: g["log"] = g["log"].slice(-30)
	return g


static func serialize(g: Dictionary) -> String:
	return JSON.stringify(g)


static func deserialize(json: String) -> Dictionary:
	var g := create_game()
	var data: Variant = JSON.parse_string(json)
	if data is Dictionary:
		for k in g.keys():
			if data.has(k): g[k] = data[k]
	return g


static func simulate_offline(g: Dictionary, seconds: float) -> Dictionary:
	var n := mini(int(seconds), OFFLINE_CAP_S)
	var km0: float = g["km"]
	var sal0: int = g["salvage"]
	var k0: int = g["kill_count"]
	for i in n:
		if not g["running"]: break
		step(g, 1.0)
	return { "seconds": n, "km_gained": g["km"] - km0, "salvage_gained": g["salvage"] - sal0, "kills": g["kill_count"] - k0, "game_over": g["game_over"] }
