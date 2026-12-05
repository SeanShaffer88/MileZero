extends SceneTree
## Headless sim test runner: mirror of test/sim.test.mjs
## Run with: godot --headless -s res://scripts/sim_test.gd

const Core := preload("res://scripts/core.gd")

var passed := 0


func _init() -> void:
	_test("biomes transition at 5km and 12km", func():
		assert(Core.biome_at(0.0)["id"] == "suburbs")
		assert(Core.biome_at(5.0)["id"] == "timber")
		assert(Core.biome_at(12.0)["id"] == "megacity"))
	_test("distance advances continuously", func():
		var g := Core.create_game()
		for i in 600: Core.step(g)
		assert(g["km"] > 0.2 and g["km"] < 1.0 and g["running"]))
	_test("meters drain while marching", func():
		var g := Core.create_game()
		for i in 100: Core.step(g)
		assert(g["op"]["thirst"] < 100.0 and g["op"]["hunger"] < 100.0 and g["op"]["energy"] < 100.0))
	_test("low thirst slows movement", func():
		var g := Core.create_game()
		g["op"]["thirst"] = 5.0
		assert(Core.move_speed(g) < Core.BASE_SPEED))
	_test("risk multiplier at <25%", func():
		var g := Core.create_game()
		assert(Core.risk_multiplier(g) == 1.0)
		g["op"]["hunger"] = 10.0
		assert(Core.risk_multiplier(g) == 1.5))
	_test("auto combat kills and awards salvage", func():
		var g := Core.create_game()
		for i in 3000:
			if g["kill_count"] > 0 or not g["running"]: break
			Core.step(g)
		assert(g["kill_count"] > 0 and g["salvage"] > 0))
	_test("stim heals with cooldown", func():
		var g := Core.create_game()
		g["op"]["hp"] = 10.0
		assert(Core.use_stim(g) and g["op"]["hp"] == 55.0)
		assert(not Core.use_stim(g))
		g["cooldowns"]["stim"] = 0.0
		assert(Core.use_stim(g) and g["op"]["hp"] == 80.0))
	_test("overclock costs energy and expires", func():
		var g := Core.create_game()
		assert(Core.use_overclock(g) and g["op"]["energy"] == 60.0)
		for i in 70: Core.step(g)
		assert(Core.derived(g)["overclock"] == 1.0))
	_test("consume restores most depleted meter", func():
		var g := Core.create_game()
		g["op"]["thirst"] = 10.0
		g["op"]["hunger"] = 10.0
		assert(Core.use_consume(g) and g["op"]["thirst"] == 45.0))
	_test("weapon swap changes cadence", func():
		var g := Core.create_game()
		assert(Core.swap_weapon(g, "rifle") and g["weapon_id"] == "rifle")
		assert(Core.derived(g)["w"]["dmg"] > Core.WEAPONS["smg"]["dmg"]))
	_test("upgrades cost salvage and respect max", func():
		var g := Core.create_game()
		g["salvage"] = 100000
		assert(Core.buy_upgrade(g, "damage"))
		for i in 20: Core.buy_upgrade(g, "damage")
		assert(Core.up_level(g, "damage") == Core.UPGRADES["damage"]["max"])
		assert(not Core.buy_upgrade(g, "damage")))
	_test("survival upgrades expand capacities", func():
		var g := Core.create_game()
		g["salvage"] = 100000
		Core.buy_upgrade(g, "canteen")
		assert(Core.derived(g)["max_thirst"] == 125.0))
	_test("5-minute idle run stays stable", func():
		var g := Core.create_game()
		for i in 3000:
			Core.step(g)
			if not g["running"]: break
		assert(g["t"] >= 299.9 or g["game_over"])
		print("  -> 5min run: km=%.2f kills=%d salvage=%d hp=%.0f game_over=%s" % [g["km"], g["kill_count"], g["salvage"], g["op"]["hp"], g["game_over"]]))
	_test("low thirst halves crit, low hunger cuts damage", func():
		var g := Core.create_game()
		var full_crit: float = Core.derived(g)["crit"]
		g["op"]["thirst"] = 10.0
		assert(Core.derived(g)["crit"] < full_crit * 0.6)
		g["op"]["thirst"] = 100.0
		g["op"]["hunger"] = 10.0
		assert(Core.derived(g)["dmg_mul"] < 0.9))
	_test("boss spawns at 5km boundary", func():
		var g := Core.create_game()
		g["km"] = Core.BOSS_EVERY_KM - 0.001
		for i in 2000:
			if g["enemies"].any(func(e): return e["type"] == "boss") or not g["running"]: break
			Core.step(g)
		assert(g["enemies"].any(func(e): return e["type"] == "boss")))
	_test("death records best km", func():
		var g := Core.create_game()
		g["km"] = 2.5
		g["op"]["hp"] = 1.0
		g["op"]["max_hp"] = 1.0
		g["enemies"].append({ "type": "brute", "hp": 1e9, "max_hp": 1e9, "dist": 5.0, "dps": 1e6, "speed": 0.0, "alive": true })
		for i in 50:
			if not g["running"]: break
			Core.step(g)
		assert(g["records"]["best_km"] >= 2.5 and g["records"]["total_runs"] == 1))
	_test("serialize/deserialize round-trips", func():
		var g := Core.create_game()
		for i in 500: Core.step(g)
		g["salvage"] = 321
		g["upgrades"]["damage"] = 3
		var g2 := Core.deserialize(Core.serialize(g))
		assert(is_equal_approx(g2["km"], g["km"]) and g2["salvage"] == 321 and g2["upgrades"]["damage"] == 3))
	_test("offline progress marches, capped at 8h", func():
		var g := Core.create_game()
		var r: Dictionary = Core.simulate_offline(g, 3600.0)
		assert(r["km_gained"] > 0.5 and r["seconds"] == 3600)
		var g2 := Core.create_game()
		assert(Core.simulate_offline(g2, 999999.0)["seconds"] == Core.OFFLINE_CAP_S))
	print("\nAll %d GDScript tests passed." % passed)
	quit(0 if passed == 18 else 1)


func _test(name: String, fn: Callable) -> void:
	fn.call()
	passed += 1
	print("PASS ", name)
