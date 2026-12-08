extends SceneTree

var checks := 0
var failures: Array[String] = []
var app: GameApp


func _init() -> void:
	_run.call_deferred()


func check(value: bool, name: String) -> void:
	checks += 1
	print("PASS " if value else "FAIL ", name)
	if not value: failures.append(name)


func _run() -> void:
	app = GameApp.new()
	root.add_child(app)
	app.settings.values["tutorial_seen"] = true
	app.history.path = "user://ndf_integration_history.json"
	app.history.records = []
	app.history.clear()
	app._start_match(7419, {"ranked": false}, [{"id": "host", "name": "QA", "character": "female", "connected": true}])
	for i in 8: await physics_frame
	check(app.session.players.size() == 1, "match starts")
	check(app.world.shelters.size() == 9 and app.world.fire_positions.size() >= 10, "cabins and campfires")
	check(app.controllers["host"].camera.current, "third person camera")
	check(app.controllers["host"].visual.player.has_animation("Idle"), "rigged survivor")
	check(app.spawns.enemies.size() >= 1 and app.spawns.animals.size() == SpawnDirector.START_ANIMALS, "ecosystem populated")
	var host_position: Vector3 = app.controllers["host"].global_position
	var nearby := 0
	var weapon_kinds := {}
	for id in app.session.items:
		var drop: Dictionary = app.session.items[id]
		if (drop["position"] as Vector3).distance_to(host_position) < 70.0: nearby += 1
		if app.session.weapons.has(drop["item_id"]): weapon_kinds[drop["item_id"]] = true
	check(nearby >= 15, "loot near spawn (%d)" % nearby)
	check(weapon_kinds.size() >= 6, "varied weapons on the map (%d kinds)" % weapon_kinds.size())
	for id in app.session.items.keys():
		if (app.session.items[id]["position"] as Vector3).distance_to(host_position) < 80.0: app.session.items.erase(id)
	app._loot_left = 0.0
	app._top_up_loot(0.1)
	var refilled := 0
	for id in app.session.items:
		if (app.session.items[id]["position"] as Vector3).distance_to(host_position) < 70.0: refilled += 1
	check(refilled == 2, "loot keeps appearing around the player")
	var close_animals := 0
	for animal in app.spawns.animals.values():
		if animal.global_position.distance_to(host_position) < 70.0: close_animals += 1
	check(close_animals >= 15, "animals roam near the player (%d)" % close_animals)
	check(app.ui.root.size == root.get_visible_rect().size, "responsive root")
	check(app.ui.hud.size == root.get_visible_rect().size, "responsive hud")
	paused = true
	app.ui.show_tutorial()
	for button in app.ui.root.find_children("*", "Button", true, false):
		if button.text == "ENTENDI": button.pressed.emit()
	check(not paused and is_instance_valid(app.ui.hud), "tutorial close resumes match")
	app.network.match_active = true
	var active_root := app.ui.root
	app.network._emit_lobby()
	check(app.ui.root == active_root, "active match ignores lobby updates")
	app.network.match_active = false
	_touch()
	for item_id in ["bandage", "water", "fruit", "wood"]: app.session.give_item("host", item_id, 1)
	app.ui.toggle_inventory()
	await process_frame
	var inventory_rect: Rect2 = app.ui._inventory_panel.get_global_rect()
	check(inventory_rect.position >= Vector2.ZERO and inventory_rect.end <= app.ui.root.size, "inventory inside viewport")
	var close_button: Button
	for button in app.ui._inventory_panel.find_children("*", "Button", true, false):
		if button.text == "FECHAR": close_button = button
	check(close_button != null and close_button.get_global_rect().end.y <= inventory_rect.end.y, "inventory close action visible")
	var labels_readable := false
	for label in app.ui._inventory_panel.find_children("*", "Label", true, false):
		if label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS and label.custom_minimum_size.x >= 160: labels_readable = true
	check(labels_readable, "inventory item labels legible")
	app.ui.close_inventory()
	app._request_pause()
	await process_frame
	var pause_rect: Rect2 = app.ui._pause_panel.get_global_rect()
	check(paused and pause_rect.position >= Vector2.ZERO and pause_rect.end <= app.ui.root.size, "pause inside viewport")
	app.ui.resume_requested.emit()
	check(not paused, "resume closes pause state")
	var player: SurvivorController = app.controllers["host"]
	app.session.tick(0.6)
	var enemy := app.spawns.spawn_enemy_at("zombie", player.global_position + Vector3(0, 0, -3))
	enemy.position.y = app.world.height_at(enemy.position.x, enemy.position.z) + 0.1
	await physics_frame
	await physics_frame
	app.session.give_item("host", "pistol", 1)
	player.equip("pistol")
	var aim := (enemy.global_position + Vector3.UP - (player.global_position + Vector3.UP * 1.4)).normalized()
	app._perform_attack(player, {"weapon": "pistol", "direction": aim})
	check(enemy.hp < enemy.max_hp, "real raycast damages enemy")
	app.session.tick(0.4)
	app._perform_attack(player, {"weapon": "pistol", "direction": aim})
	check(enemy.state == "dead" and app.session.score.monster_points >= 100, "kill and score once")
	var raw_before := _raw_meat_count()
	var animal: AnimalActor = app.spawns.animals.values()[0]
	animal.kill()
	await process_frame
	check(_raw_meat_count() > raw_before, "animal drops raw food")
	app.session.give_item("host", "revolver", 1)
	app.session.give_item("host", "ammo_38", 12)
	app.session.players["host"].inventory.magazines["revolver"] = 0
	check(app.session.begin_reload("host", "revolver"), "revolver reloads with .38")
	app.session.tick(2.4)
	check(int(app.session.players["host"].inventory.magazines["revolver"]) == 6, "revolver holds six")
	player.equip("knife")
	player._equip_slot(1)
	check(player.equipped == "revolver", "slot picks best owned sidearm")
	app.session.players["host"].hp = 100
	var car := VehicleActor.new()
	app.traffic.add_child(car)
	car.setup("qa-car", 1, 0, 99)
	car.position = player.global_position
	car.speed = 22
	car.impacted.connect(app.traffic._on_impact)
	car._physics_process(1.0 / 60.0)
	check(app.session.players["host"].damage_received > 0, "vehicle collision damages player")
	var again: float = app.session.players["host"].damage_received
	car._physics_process(1.0 / 60.0)
	check(app.session.players["host"].damage_received == again, "vehicle impact idempotent")
	var traffic_enemy := app.spawns.spawn_enemy_at("zombie_brute", player.global_position)
	await physics_frame
	await physics_frame
	var hp_before: float = traffic_enemy.hp
	car.position = traffic_enemy.position
	car._physics_process(1.0 / 60.0)
	check(traffic_enemy.hp < hp_before, "vehicle collision damages monster")
	var traffic_animal: AnimalActor = app.spawns.animals.values()[0]
	car.position = traffic_animal.position
	car._physics_process(1.0 / 60.0)
	check(traffic_animal.state == "dead", "vehicle collision kills fauna")
	for i in 3:
		app.session.players["host"].invulnerable_left = 0
		app.session.apply_damage("host", 200, "QA")
		if i < 2: app.session.tick(5.0)
	check(app.session.ended and app.history.records.size() == 1, "third death and history")
	check(app.ui.root != null, "result screen")
	app.ui.show_menu()
	var previous_root := app.ui.root
	var solo_button: Button
	for button in previous_root.find_children("*", "Button", true, false):
		if button.text == "JOGAR SOLO": solo_button = button
	check(solo_button != null, "main menu solo button")
	if solo_button:
		solo_button.pressed.emit()
		check(app.ui.root != previous_root and not previous_root.is_inside_tree() and previous_root.is_queued_for_deletion(), "deferred menu replacement")
	var history_path := app.history.path
	app.audio.stop_all()
	await create_timer(0.4).timeout
	app.queue_free()
	for i in 10: await process_frame
	for path in [history_path, history_path + ".bak", history_path + ".tmp"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("INTEGRATION_QA checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


func _raw_meat_count() -> int:
	var result := 0
	for item in app.session.items.values():
		if item["item_id"] == "raw_meat": result += int(item["count"])
	return result


func _touch() -> void:
	var touch := app.ui.touch
	touch.visible = true
	touch._ready()
	var positions: Dictionary = touch.button_positions()
	var left := Vector2(touch.size.x * 0.14, touch.size.y * 0.72)
	var right := Vector2(touch.size.x * 0.62, touch.size.y * 0.38)
	for action in positions:
		check(Rect2(Vector2.ZERO, touch.size).has_point(positions[action]), "touch button on screen: " + action)
		check(touch._hit_button(positions[action]) == action, "touch button reachable: " + action)
	_touch_event(touch, 1, left, true)
	_drag_event(touch, 1, left + Vector2(48, 0))
	_touch_event(touch, 2, right, true)
	_drag_event(touch, 2, right + Vector2(-40, 20))
	_touch_event(touch, 3, positions["attack"], true)
	check(touch.move.x > 0.5, "left analog moves")
	check(not touch.sprinting, "partial push walks")
	var look := touch.consume_look()
	check(look.length() > 0.5 and look.x < 0.0, "right swipe camera")
	check(touch.buttons.get("attack", false), "simultaneous attack")
	_drag_event(touch, 3, positions["attack"] + Vector2(30, -12))
	check(touch.consume_look().x > 20.0, "attack finger steers camera")
	_drag_event(touch, 1, left + Vector2(200, 0))
	check(touch.sprinting and touch.move.length() > 0.9, "full push sprints")
	_touch_event(touch, 1, left, false)
	check(touch.move == Vector2.ZERO and not touch.sprinting and touch.buttons.get("attack", false), "independent finger release")
	_touch_event(touch, 2, right, false)
	_touch_event(touch, 3, positions["attack"], false)
	check(touch.consume_look() == Vector2.ZERO and not touch.buttons.get("attack", false), "touch release")
	touch.buttons["just_attack"] = false
	_touch_event(touch, 5, positions["aim"], true)
	_touch_event(touch, 5, positions["aim"], false)
	check(touch.buttons.get("aim", false), "aim toggles on")
	_touch_event(touch, 5, positions["aim"], true)
	_touch_event(touch, 5, positions["aim"], false)
	check(not touch.buttons.get("aim", false), "aim toggles off")
	_touch_event(touch, 6, positions["weapon_next"], true)
	check(touch.buttons.get("just_weapon_next", false), "weapon switch button")
	_touch_event(touch, 6, positions["weapon_next"], false)
	touch.buttons.clear()
	var previous_scale := root.content_scale_size
	root.content_scale_size = Vector2i(640, 360)
	touch.size = Vector2(640, 360)
	var scaled_attack: Vector2 = touch.button_positions()["attack"]
	_touch_event(touch, 4, scaled_attack, true)
	check(touch.buttons.get("attack", false), "scaled screen touch coordinates")
	_touch_event(touch, 4, scaled_attack, false)
	touch.buttons["just_attack"] = false
	root.content_scale_size = previous_scale
	touch.size = root.get_visible_rect().size
	var local_player: SurvivorController = app.controllers["host"]
	var yaw_before := local_player.yaw
	local_player.touch_look = Vector2(-100, 0)
	local_player._physics_process(1.0 / 60.0)
	check(local_player.yaw > yaw_before + 0.3, "touch swipe rotates camera without mouse capture")
	local_player.touch_buttons = {"just_inventory": true, "just_pause": true}
	var ui_input := local_player._read_input(0.016)
	check(local_player.touch_buttons.get("just_inventory", false) and local_player.touch_buttons.get("just_pause", false) and not ui_input["just"].has("inventory") and not ui_input["just"].has("pause"), "ui actions preserved for interface")
	local_player.touch_buttons = {}
	local_player.touch_move = Vector2(0, -1)
	local_player.yaw = 0.0
	for i in 20: local_player._physics_process(1.0 / 60.0)
	var forward := -local_player.visual.global_basis.z
	var face := local_player.visual.facing.global_basis.z
	check(forward.z < -0.9 and face.z < -0.9, "survivor faces where it walks")
	local_player.touch_move = Vector2.ZERO


func _touch_event(touch: TouchControls, index: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	touch._input(event)


func _drag_event(touch: TouchControls, index: int, position: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	touch._input(event)
