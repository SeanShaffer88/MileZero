extends Control
## MileZero main scene — portrait 9:16 layout built in code.
## Top strip: biome + odometer + THIRST/HUNGER/ENERGY bars.
## Center: scrolling road viewport with auto-combat. Bottom: thumb dock.

const Core := preload("res://scripts/core.gd")

var g: Dictionary
var viewport: RoadView
var biome_label: Label
var odo_label: Label
var bars := {}
var salvage_label: Label
var log_label: Label
var drawer: PanelContainer
var weapon_buttons := {}
var stim_btn: Button
var over_btn: Button
var consume_btn: Button
var upgrade_grid: GridContainer
var overlay: PanelContainer
var ov_stats: Label
const SAVE_PATH := "user://milezero_save.json"


func _ready() -> void:
	g = _load_or_new()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _load_or_new() -> Dictionary:
	var ng := Core.create_game()
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		var saved: Dictionary = Core.deserialize(f.get_as_text())
		f.close()
		var away: float = (Time.get_unix_time_from_system() - saved.get("saved_at", 0.0))
		if away > 60.0 and saved.get("running", false):
			var r: Dictionary = Core.simulate_offline(saved, away)
			saved["log"].append("While away (%d min): +%.2f km, +%d scrap" % [int(r["seconds"] / 60.0), r["km_gained"], r["salvage_gained"]])
		return saved
	return ng


func _save() -> void:
	g["saved_at"] = Time.get_unix_time_from_system()
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(Core.serialize(g))
	f.close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save()
		get_tree().quit()


func _process(delta: float) -> void:
	# idle loop: fixed-step simulation
	var acc := delta
	while acc > 0.0 and g["running"]:
		var dt: float = minf(Core.TICK, acc)
		Core.step(g, dt)
		acc -= dt
	_refresh_ui()
	if g["game_over"] and not overlay.visible:
		overlay.visible = true
		ov_stats.text = "%.2f km   %d kills   %d scrap\nBEST %.2f km" % [g["km"], g["kill_count"], g["salvage"], g["records"].get("best_km", 0.0)]
		_save()


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	# --- top strip ---
	var top := PanelContainer.new()
	top.custom_minimum_size = Vector2(0, 150)
	root.add_child(top)
	var top_v := VBoxContainer.new()
	top.add_child(top_v)
	var row1 := HBoxContainer.new()
	top_v.add_child(row1)
	biome_label = Label.new()
	biome_label.add_theme_font_size_override("font_size", 34)
	row1.add_child(biome_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(spacer)
	odo_label = Label.new()
	odo_label.add_theme_font_size_override("font_size", 40)
	row1.add_child(odo_label)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 16)
	top_v.add_child(row2)
	for id in ["hp", "thirst", "hunger", "energy"]:
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lab := Label.new()
		lab.text = id.to_upper()
		lab.add_theme_font_size_override("font_size", 22)
		vb.add_child(lab)
		var bar := ProgressBar.new()
		bar.min_value = 0
		bar.max_value = 100
		bar.show_percentage = true
		bar.custom_minimum_size = Vector2(0, 26)
		vb.add_child(bar)
		row2.add_child(vb)
		bars[id] = bar

	# --- center viewport ---
	viewport = RoadView.new()
	viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport.game = g
	root.add_child(viewport)

	# --- bottom thumb dock ---
	var dock := PanelContainer.new()
	dock.custom_minimum_size = Vector2(0, 330)
	root.add_child(dock)
	var dv := VBoxContainer.new()
	dock.add_child(dv)
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	dv.add_child(btn_row)
	stim_btn = _mk_btn("STIM / HEAL", btn_row)
	stim_btn.pressed.connect(func(): Core.use_stim(g))
	over_btn = _mk_btn("OVERCLOCK", btn_row)
	over_btn.pressed.connect(func(): Core.use_overclock(g))
	consume_btn = _mk_btn("CONSUME", btn_row)
	consume_btn.pressed.connect(func(): Core.use_consume(g))
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 12)
	dv.add_child(row3)
	for id in Core.WEAPONS.keys():
		var b := _mk_btn(Core.WEAPONS[id]["name"], row3)
		b.toggle_mode = true
		b.pressed.connect(func(): Core.swap_weapon(g, id))
		weapon_buttons[id] = b
	var loadout_btn := _mk_btn("LOADOUT & UPGRADES", row3)
	loadout_btn.pressed.connect(_toggle_drawer)
	salvage_label = Label.new()
	salvage_label.add_theme_font_size_override("font_size", 28)
	row3.add_child(salvage_label)

	# --- game over overlay ---
	overlay = PanelContainer.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	add_child(overlay)
	var ov := VBoxContainer.new()
	overlay.add_child(ov)
	var title := Label.new()
	title.text = "SIGNAL LOST"
	title.add_theme_font_size_override("font_size", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(title)
	ov_stats = Label.new()
	ov_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(ov_stats)
	var restart := Button.new()
	restart.text = "NEW RUN"
	restart.pressed.connect(func():
		DirAccess.remove_absolute(SAVE_PATH)
		g = Core.create_game()
		overlay.visible = false
		_refill_upgrades())
	ov.add_child(restart)

	# --- slide-up drawer ---
	drawer = PanelContainer.new()
	drawer.custom_minimum_size = Vector2(0, 620)
	drawer.visible = false
	root.add_child(drawer)
	var scroll := ScrollContainer.new()
	drawer.add_child(scroll)
	upgrade_grid = GridContainer.new()
	upgrade_grid.columns = 2
	upgrade_grid.add_theme_constant_override("h_separation", 10)
	upgrade_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(upgrade_grid)
	_refill_upgrades()
	log_label = Label.new()
	log_label.add_theme_font_size_override("font_size", 20)


func _mk_btn(text: String, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 96)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 26)
	parent.add_child(b)
	return b


func _toggle_drawer() -> void:
	drawer.visible = not drawer.visible
	_refill_upgrades()


func _refill_upgrades() -> void:
	for c in upgrade_grid.get_children():
		c.queue_free()
	for id in Core.UPGRADES.keys():
		var u: Dictionary = Core.UPGRADES[id]
		var lvl := Core.up_level(g, id)
		var b := Button.new()
		var cost := Core.upgrade_cost(id, lvl) if lvl < u["max"] else -1
		b.text = "%s  lv%d/%d\n%s" % [u["name"], lvl, u["max"], ("MAX" if cost < 0 else "%d salvage" % cost)]
		b.disabled = cost < 0 or g["salvage"] < cost
		b.pressed.connect(func(): if Core.buy_upgrade(g, id): _refill_upgrades())
		upgrade_grid.add_child(b)


func _refresh_ui() -> void:
	var b := Core.biome_at(g["km"])
	biome_label.text = b["name"]
	odo_label.text = "%05.2f km" % g["km"]
	var o: Dictionary = g["op"]
	bars["hp"].max_value = o["max_hp"]
	bars["hp"].value = o["hp"]
	bars["thirst"].max_value = o["max_thirst"]
	bars["thirst"].value = o["thirst"]
	bars["hunger"].max_value = o["max_hunger"]
	bars["hunger"].value = o["hunger"]
	bars["energy"].max_value = o["max_energy"]
	bars["energy"].value = o["energy"]
	salvage_label.text = "SCRAP %d" % g["salvage"]
	for id in weapon_buttons:
		weapon_buttons[id].button_pressed = id == g["weapon_id"]
	viewport.queue_redraw()


## Road viewport: high-angle scrolling road, operative, hostiles, pickups.
class RoadView extends Control:
	var game: Dictionary
	const ROAD_W := 340.0

	func _draw() -> void:
		if game.is_empty():
			return
		var b: Dictionary = MileZeroCore.biome_at(game["km"])
		var size := get_size()
		var cx := size.x * 0.5
		# ground
		var ground := Color(0.16, 0.15, 0.13) if b["id"] != "megacity" else Color(0.13, 0.13, 0.16)
		draw_rect(Rect2(0, 0, size.x, size.y), ground)
		# road scrolling upward; scroll offset from distance in meters
		var scroll: float = fmod(game["km"] * 1000.0 * 3.0, 160.0)
		var road := Rect2(cx - ROAD_W / 2, -160, ROAD_W, size.y + 320)
		draw_rect(road, Color(0.10, 0.10, 0.11))
		# lane dashes
		for y in range(-160, int(size.y) + 160, 160):
			draw_rect(Rect2(cx - 6, y + scroll, 12, 70), Color(0.45, 0.42, 0.30))
		# shoulders / grass tufts
		for i in range(24):
			var gy := fmod(i * 173.0 + scroll * 1.7, size.y + 80.0) - 40.0
			var gx := cx + (ROAD_W / 2 + 30.0) * (1.0 if i % 2 == 0 else -1.0) + sin(i * 12.9) * 40.0
			draw_rect(Rect2(gx, gy, 14, 26), Color(0.20, 0.32, 0.16))
		# pickups
		for p in game["pickups"]:
			var py := size.y - clampf((p["dist"] / 900.0), 0.0, 1.0) * size.y
			var col := Color(0.9, 0.8, 0.2) if p["kind"] == "salvage" else Color(0.3, 0.6, 0.9)
			draw_rect(Rect2(cx - 160 + (hash(p["dist"]) % 200), py, 18, 18), col)
		# enemies
		for e in game["enemies"]:
			if not e["alive"]:
				continue
			var py := size.y - clampf((e["dist"] / 900.0), 0.0, 1.0) * size.y
			var ex := cx + 60.0 + (hash(e["dist"]) % 120)
			var sc: float = 3.0 if e["type"] == "boss" else 1.0
			var col := Color(0.36, 0.06, 0.08) if e["type"] == "boss" else Color(0.55, 0.15, 0.12)
			draw_rect(Rect2(ex - 16 * sc, py - 32 * sc, 32 * sc, 32 * sc), col)
			draw_rect(Rect2(ex - 16 * sc, py - 40 * sc, 32 * sc, 8), Color(0.7, 0.2, 0.15) * (e["hp"] / e["max_hp"]))
		# operative (bottom center)
		var oy := size.y - 140.0
		draw_rect(Rect2(cx - 20, oy - 44, 40, 44), Color(0.12, 0.16, 0.22)) # body
		draw_rect(Rect2(cx - 14, oy - 62, 28, 20), Color(0.75, 0.55, 0.40)) # head
		draw_rect(Rect2(cx + 20, oy - 40, 46, 10), Color(0.8, 0.8, 0.85)) # weapon
		if game["t"] < game["overclock_until"]:
			draw_rect(Rect2(cx - 26, oy - 68, 52, 56), Color(0.9, 0.2, 0.1, 0.35))
		# long shadow
		draw_rect(Rect2(cx - 20 + 30, oy + 4, 40, 14), Color(0, 0, 0, 0.35))
