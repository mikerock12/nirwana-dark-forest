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
	var survivor: SurvivorController = app.controllers["host"]
	check(not survivor.flashlight_enabled and not survivor.flashlight.visible and survivor.visual.flashlight_model.get_parent().name.to_lower().begins_with("handslot"), "flashlight starts in left hand when off")
	survivor.set_flashlight(true)
	check(survivor.flashlight.visible and survivor.visual.flashlight_model.get_parent().name.to_lower().begins_with("handslot"), "flashlight stays in left hand when lit")
	await process_frame
	survivor._orient_flashlight()
	var flashlight_alignment := (-survivor.flashlight.global_basis.z).normalized().dot(-survivor.camera.global_basis.z)
	check(flashlight_alignment > 0.98, "lit flashlight beam follows the camera aim (alignment %.3f)" % flashlight_alignment)
	check(survivor.visual.flashlight_model.rotation.is_equal_approx(Vector3(PI * 0.5, 0.0, 0.0)), "flashlight mesh keeps natural hand grip rotation")
	survivor.set_flashlight(false)
	check(not survivor.flashlight.visible and survivor.visual.flashlight_model.get_parent().name.to_lower().begins_with("handslot"), "flashlight remains in left hand when off")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(36, -14)
	var old_yaw := survivor.yaw
	var old_pitch := survivor.pitch
	if DisplayServer.get_name() == "headless": survivor.apply_mouse_motion(mouse.relative)
	else: survivor._input(mouse)
	check(survivor.yaw < old_yaw and survivor.pitch > old_pitch, "captured mouse rotates the camera")
	survivor.equip("pistol")
	survivor.touch_buttons = {"aim": true}
	survivor._physics_process(1.0 / 60.0)
	check(survivor.aiming and survivor.spring.spring_length == 0.0 and survivor.camera.position.z < -0.1, "aiming moves camera in front of head")
	check(survivor.visual.first_person_hidden and not survivor.visual.facing.visible, "aiming hides third-person body")
	check(survivor.fps_view != null and survivor.fps_view.visible and survivor.fps_view.weapon_root != null and survivor.fps_view.right_hand.visible and survivor.fps_view.left_hand.visible, "aiming shows FPS weapon and hands")
	var aim_yaw := survivor.yaw
	if DisplayServer.get_name() == "headless": survivor.apply_mouse_motion(mouse.relative)
	else: survivor._input(mouse)
	check(survivor.yaw < aim_yaw and survivor.aim_offset == Vector2.ZERO and survivor.aim_screen_point() == root.get_visible_rect().size * 0.5, "FPS aim rotates camera with centered crosshair")
	survivor.touch_buttons = {}
	survivor._physics_process(1.0 / 60.0)
	check(not survivor.aiming and not survivor.visual.first_person_hidden and survivor.visual.facing.visible and not survivor.fps_view.visible, "releasing aim returns to third person")
	survivor.touch_mode = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var touchpad_yaw := survivor.yaw
	survivor._input(mouse)
	check(survivor.yaw < touchpad_yaw, "Android touchpad mouse motion rotates the camera")
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	var emulated_yaw := survivor.yaw
	survivor._input(mouse)
	check(survivor.yaw == emulated_yaw, "touch-emulated mouse does not steer the camera")
	mouse.device = 0
	survivor.touch_mode = false
	survivor.aiming = false
	survivor.aim_offset = Vector2.ZERO
	survivor.equip("knife")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _movement_world()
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
	var grounded_animals := 0
	for animal in app.spawns.animals.values():
		if animal.global_position.distance_to(host_position) < 70.0: close_animals += 1
		var ground_y := app.world.surface_height_at(animal.global_position.x, animal.global_position.z)
		if animal.global_position.y >= ground_y - 0.12 and animal.global_position.y <= ground_y + 0.35:
			grounded_animals += 1
	check(close_animals >= 15, "animals roam near the player (%d)" % close_animals)
	check(grounded_animals == app.spawns.animals.size(), "all roaming animals stay on the ground (%d/%d)" % [grounded_animals, app.spawns.animals.size()])
	var grounded_pickups := 0
	for pickup in app.pickups.values():
		if not is_instance_valid(pickup): continue
		var surface := app.world.surface_height_at(pickup.global_position.x, pickup.global_position.z)
		if absf(pickup.global_position.y - surface) <= 0.08:
			grounded_pickups += 1
	check(grounded_pickups == app.pickups.size() and grounded_pickups > 0, "all world pickups sit on the rendered surface (%d/%d)" % [grounded_pickups, app.pickups.size()])
	var grounded_fires := 0
	for fire in app.world.fire_positions:
		var surface := app.world.surface_height_at(fire.x, fire.z)
		if absf(fire.y - surface) <= 0.08:
			grounded_fires += 1
	check(grounded_fires == app.world.fire_positions.size(), "all campfires rest on the ground or cabin floor (%d/%d)" % [grounded_fires, app.world.fire_positions.size()])
	# Walk a deer and boar across sloped forest terrain and confirm they never sink or float.
	for species in ["deer", "boar", "rabbit"]:
		var walker := AnimalActor.new()
		app.spawns.add_child(walker)
		walker.position = Vector3(28.0, app.world.surface_height_at(28.0, -35.0), -35.0)
		walker.setup("qa-walk-" + species, species, 91, app.world)
		walker._direction = Vector3(0.7, 0.0, 0.7).normalized()
		walker._decision = 10.0
		walker._flee = 3.0
		var worst_err := 0.0
		for i in 60:
			walker._physics_process(1.0 / 60.0)
			var floor_y := _ground_y(walker.global_position + Vector3.UP * 3.0)
			if floor_y > -500.0:
				worst_err = maxf(worst_err, absf(walker.global_position.y - floor_y))
		check(worst_err < 0.14, "%s walks cleanly over sloped ground (max error %.3f)" % [species, worst_err])
		walker.queue_free()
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
	await process_frame
	app.ui.touch.visible = false
	var escape := InputEventAction.new()
	escape.action = "pause"
	escape.pressed = true
	app.ui.toggle_inventory()
	await process_frame
	app.ui._input(escape)
	await process_frame
	check(not is_instance_valid(app.ui._inventory_panel) and (DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED), "Esc closes inventory and restores mouse")
	app._request_pause()
	await process_frame
	app.ui._input(escape)
	await process_frame
	check(not paused and not is_instance_valid(app.ui._pause_panel), "Esc resumes the pause menu")
	app._request_pause()
	await process_frame
	app.ui.show_settings("game")
	await process_frame
	app.ui._input(escape)
	await process_frame
	check(not paused and app.ui._screen == "game" and is_instance_valid(app.ui.hud), "Esc returns from game settings")
	app.settings.values["show_fps"] = true
	app.ui.settings = app.settings.values
	app.ui.show_game(app.session, "host", app.controllers["host"])
	await process_frame
	check(app.ui.hud._fps.visible and app.ui.hud._fps.get_theme_color("font_color") == Color("ffd83d") and app.ui.hud._fps.get_theme_constant("outline_size") == 6, "FPS counter is yellow with black outline")
	check(app.ui.hud._fps.position.x == 24 and app.ui.hud._fps.position.y < 180, "FPS counter stays in the upper-left corner")
	app.ui.hud.show_fps = false
	app.settings.values["show_fps"] = false
	var player: SurvivorController = app.controllers["host"]
	player.set_flashlight(true)
	var snapshot := app._make_snapshot()
	check(bool(snapshot["players"][0]["flashlight"]), "flashlight state replicates in snapshots")
	player.set_flashlight(false)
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
	var bolts := app.find_children("VisibleProjectile*", "Node3D", true, false)
	check(not bolts.is_empty() and bolts[0].get_meta("start") != bolts[0].get_meta("end"), "firearm spawns a visible projectile with a trajectory")
	var animated_bolt := Vfx.projectile(app, player.global_position, player.global_position + Vector3(0, 0, -150))
	var bolt_start := animated_bolt.global_position
	await create_timer(0.08).timeout
	for i in 3: await process_frame
	check(animated_bolt.global_position.distance_to(bolt_start) > 1.0, "projectile animates toward its target")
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
	await process_frame
	OS.delay_msec(500)
	for i in 10: await process_frame
	for path in [history_path, history_path + ".bak", history_path + ".tmp"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("INTEGRATION_QA checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


func _movement_world() -> void:
	var world := app.world
	var flat_error := 0.0
	for z in [-420.0, -180.0, 15.0, 210.0, 460.0]:
		for x in [-4.75, -2.75, 0.0, 2.75, 4.75]:
			flat_error = maxf(flat_error, absf(_ground_y(Vector3(x, 8.0, z)) - ForestWorld.ROAD_SURFACE_Y))
	check(flat_error < 0.025, "road collision stays at one height (error %.3f)" % flat_error)
	var visual := world.get_node_or_null("RoadVisual")
	check(visual != null and visual.find_children("*", "CollisionShape3D", true, false).is_empty(), "road visuals do not collide")
	check(world.get_node_or_null("RoadCollision") is StaticBody3D, "road collision is a separate body")
	var asphalt := visual.get_node_or_null("Asphalt") as MeshInstance3D
	check(asphalt != null and asphalt.material_override.albedo_texture != null and asphalt.material_override.normal_texture != null, "asphalt has albedo and normal textures")
	var road_uvs: PackedVector2Array = asphalt.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	check(road_uvs.size() >= 4 and road_uvs[0] != road_uvs[1], "road UVs vary across the surface")
	world.set_weather(1.0, 0.0)
	check(asphalt.material_override.roughness < 0.3, "wet weather changes the rendered asphalt")
	world.set_weather(0.0, 0.0)
	check(visual.get_node_or_null("RoadPits") == null and visual.get_node_or_null("RoadCracks") == null, "road wear does not create fake holes")
	var sample := Vector3(35.4, 0, 33.7)
	check(absf(world.surface_height_at(sample.x, sample.z) - _ground_y(sample + Vector3.UP * 8.0)) < 0.002, "visual placement matches the terrain triangle")
	world.clutter.update_focus(sample)
	var clutter: Node3D = world.clutter.chunks[Vector2i(1, 1)]
	var grass := clutter.get_node_or_null("grass") as MultiMeshInstance3D
	check(grass != null and grass.multimesh.instance_count > 0, "ground clutter has grass instances")
	var grass_point := Vector3(sample.x, world.surface_height_at(sample.x, sample.z), sample.z)
	var placed := world.clutter._placement("grass", grass_point, RandomNumberGenerator.new())
	check(placed.origin == grass_point, "grass placement preserves exact rendered ground contact")
	var shoulder := _ground_y(Vector3(8.0, 8.0, 40.0))
	check(absf(shoulder - ForestWorld.SHOULDER_Y) < 0.04, "shoulder sits below the asphalt (%.2f)" % shoulder)
	var doors := 0
	var blocked := 0
	var door_error := 0.0
	for entry in world.cabin_entries:
		doors += 1
		var outside: Vector3 = entry["outside"]
		var level := float(entry["level"])
		door_error = maxf(door_error, absf(_ground_y(Vector3(outside.x, level + 4.0, outside.z)) - level))
		if not _capsule_clear(outside, entry["inside"]): blocked += 1
	check(doors == 9 and door_error < 0.06, "cabin entrances match the ground (error %.3f)" % door_error)
	check(blocked == 0, "cabin doors are passable (%d blocked)" % blocked)
	var player: SurvivorController = app.controllers["host"]
	player.set_physics_process(false)
	var home := player.global_position
	var home_yaw := player.yaw
	var mask := player.collision_mask
	player.collision_mask = 1
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(8.6, 2.0, 240.0)
	player.yaw = PI * 0.5
	player.touch_move = Vector2.ZERO
	player.touch_buttons = {}
	for i in 50:
		player._physics_process(1.0 / 60.0)
	var curb := player.global_position
	check(absf(curb.y - ForestWorld.SHOULDER_Y) < 0.1, "stands on the shoulder before the curb (y %.2f)" % curb.y)
	player.touch_move = Vector2(0, -1)
	for i in 100:
		player._physics_process(1.0 / 60.0)
	player.touch_move = Vector2.ZERO
	check(player.global_position.x < 5.0, "steps onto the road instead of stopping (x %.2f)" % player.global_position.x)
	check(absf(player.global_position.y - ForestWorld.ROAD_SURFACE_Y) < 0.15, "road step lands on the slab (y %.2f)" % player.global_position.y)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.global_position = Vector3(2.0, ForestWorld.ROAD_SURFACE_Y + 0.3, 80.0)
	for i in 12:
		player._physics_process(1.0 / 60.0)
	var step := StaticBody3D.new()
	step.collision_layer = 1
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 0.45, 1.1)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = 0.225
	step.add_child(shape)
	app.add_child(step)
	step.global_position = Vector3(player.global_position.x, ForestWorld.ROAD_SURFACE_Y, player.global_position.z - 1.35)
	await physics_frame
	var before := player.global_position
	player.touch_move = Vector2(0, -1)
	var climbed := before.y
	for i in 80:
		player._physics_process(1.0 / 60.0)
		climbed = maxf(climbed, player.global_position.y)
	player.touch_move = Vector2.ZERO
	check(climbed > ForestWorld.ROAD_SURFACE_Y + 0.3, "steps up a 0.45 m obstacle (peak y %.2f)" % climbed)
	check(player.global_position.z < before.z - 1.4, "keeps moving over the obstacle (z %.2f)" % player.global_position.z)
	step.queue_free()
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(2.0, ForestWorld.ROAD_SURFACE_Y + 0.2, 120.0)
	for i in 15:
		player._physics_process(1.0 / 60.0)
	var feet := player.global_position.y
	player.touch_buttons = {"just_jump": true}
	player._physics_process(1.0 / 60.0)
	var jumped := player.velocity.y
	player.touch_buttons = {}
	check(jumped > 5.0, "jump pushes upward")
	var rose := false
	var airborne := false
	for i in 20:
		player._physics_process(1.0 / 60.0)
		if not player.is_on_floor(): airborne = true
		if player.global_position.y > feet + 0.45: rose = true
	check(airborne and rose, "jump leaves the ground")
	for i in 8:
		if not player.is_on_floor(): break
		player.touch_buttons = {"just_jump": true}
		player._physics_process(1.0 / 60.0)
		player.touch_buttons = {}
		player._physics_process(1.0 / 60.0)
	var kicks: Array = []
	var on_attack := func(_id, action, payload):
		if action == "attack": kicks.append(payload)
	player.command.connect(on_attack)
	player.touch_buttons = {"just_attack": true}
	player._physics_process(1.0 / 60.0)
	player.touch_buttons = {}
	check(not player.is_on_floor() and kicks.size() == 1 and bool(kicks[0].get("flying_kick", false)), "airborne melee emits a flying kick")
	player.command.disconnect(on_attack)
	for i in 50:
		player._physics_process(1.0 / 60.0)
	player.touch_buttons = {"just_crouch": true}
	player._physics_process(1.0 / 60.0)
	player.touch_buttons = {}
	check(player.crouched and not player.prone, "crouch toggles on")
	check(player.body_height() < 1.35 and player.body_height() > 0.9, "crouch shrinks the capsule (%.2f)" % player.body_height())
	check(absf(player.visual.scale.y - 1.0) < 0.02, "crouch does not squash the model")
	for i in 12:
		player._physics_process(1.0 / 60.0)
	check(player.visual.stance_name() == "crouch", "crouch uses a pose")
	var crouched_at := player.global_position
	var crouched_yaw := player.visual.rotation.y
	player.touch_move = Vector2.ZERO
	player.velocity = Vector3.ZERO
	for i in 40:
		player._physics_process(1.0 / 60.0)
	var orbit := Vector2(player.global_position.x - crouched_at.x, player.global_position.z - crouched_at.z).length()
	check(orbit < 0.35, "crouch does not orbit the body (%.2f m)" % orbit)
	check(absf(angle_difference(player.visual.rotation.y, crouched_yaw)) < 0.35, "crouch does not spin the facing")
	check(player.global_position.y >= _ground_y(player.global_position + Vector3.UP * 3.0) - 0.06, "crouch stays on the floor (y %.2f)" % player.global_position.y)
	player.touch_buttons = {"just_crouch": true}
	player._physics_process(1.0 / 60.0)
	player.touch_buttons = {}
	check(player.prone and player.body_height() < 0.7, "second crouch press goes prone (%.2f)" % player.body_height())
	for i in 12:
		player._physics_process(1.0 / 60.0)
	check(player.visual.stance_name() == "prone" and absf(player.visual.facing.rotation.z) < 0.05 and player.visual.facing.rotation.x > 1.0, "prone lies face-down instead of sideways")
	check(player.visual.flashlight_model.get_parent().name.to_lower().begins_with("handslot"), "flashlight stays attached to hand while prone")
	var prone_y := player.global_position.y
	for i in 30:
		player._physics_process(1.0 / 60.0)
	var prone_floor := _ground_y(player.global_position + Vector3.UP * 3.0)
	check(player.global_position.y >= prone_floor - 0.06, "prone does not sink into the floor (y %.2f, floor %.2f)" % [player.global_position.y, prone_floor])
	check(player.global_position.y <= prone_y + 0.35, "prone does not launch upward (y %.2f)" % player.global_position.y)
	player.touch_buttons = {"just_crouch": true}
	player._physics_process(1.0 / 60.0)
	player.touch_buttons = {}
	check(not player.crouched and not player.prone and player.body_height() > 1.6, "third press stands back up")
	_check_feet_contact(player)
	await _check_crosshair_shot(player)
	await _check_coop_sync(player)
	player.touch_buttons = {"crouch": true, "just_crouch": true}
	player._physics_process(1.0 / 60.0)
	player.touch_buttons = {"crouch": true}
	for i in 40:
		player._physics_process(1.0 / 60.0)
	check(player.prone, "holding crouch lies down")
	var car := VehicleActor.new()
	app.traffic.add_child(car)
	car.setup("qa-flat-road", 1, 0, 11)
	car.position = Vector3(2.75, VehicleActor.road_height(), 0.0)
	var car_y := car.position.y
	for i in 40:
		car._physics_process(1.0 / 60.0)
	check(absf(car.position.y - car_y) < 0.0001 and absf(car_y + VehicleActor.CONTACT_Y - ForestWorld.ROAD_SURFACE_Y) < 0.001, "vehicles stay on the flat road")
	car.queue_free()
	player.touch_buttons = {"just_crouch": true}
	player._physics_process(1.0 / 60.0)
	player.global_position = home
	player.velocity = Vector3.ZERO
	player.yaw = home_yaw
	player.touch_move = Vector2.ZERO
	player.touch_buttons = {}
	player._crouch_hold = 0.0
	player._kick_left = 0.0
	player.crouched = false
	player.prone = false
	player._apply_capsule()
	player.visual.set_stance(false, false, 1.0)
	player.collision_mask = mask
	player.set_physics_process(true)


func _check_feet_contact(player: SurvivorController) -> void:
	player.touch_move = Vector2.ZERO
	player.touch_buttons = {}
	player.velocity = Vector3.ZERO
	var samples := [Vector3(2.0, 0.0, 80.0), Vector3(8.5, 0.0, 40.0), Vector3(15.0, 0.0, 20.0), Vector3(15.0, 0.0, -120.0), Vector3(-15.0, 0.0, 60.0)]
	for sample in samples:
		var surface := app.world.surface_height_at(sample.x, sample.z)
		player.global_position = Vector3(sample.x, surface + 1.4, sample.z)
		player.velocity = Vector3.ZERO
		for i in 50:
			player._physics_process(1.0 / 60.0)
		var floor_y := _ground_y(player.global_position + Vector3.UP * 3.0)
		check(player.global_position.y >= floor_y - 0.06, "feet stay on the ground at (%.0f, %.0f) (y %.2f, floor %.2f)" % [sample.x, sample.z, player.global_position.y, floor_y])
		check(player.global_position.y <= floor_y + 0.55, "feet do not float at (%.0f, %.0f) (y %.2f, floor %.2f)" % [sample.x, sample.z, player.global_position.y, floor_y])


func _check_crosshair_shot(player: SurvivorController) -> void:
	player.global_position = Vector3(2.0, 0.4, 220.0)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.pitch = -0.04
	player.aim_offset = Vector2.ZERO
	player.touch_move = Vector2.ZERO
	player.touch_buttons = {"aim": true}
	for i in 8:
		player._physics_process(1.0 / 60.0)
	player.camera.force_update_transform()
	check(player.aiming and player.fps_view.visible and player.visual.first_person_hidden, "crosshair shot runs in FPS aim view")
	var reticle := player.aim_screen_point()
	var aim_from := player.camera.project_ray_origin(reticle)
	var aim_dir := player.camera.project_ray_normal(reticle)
	app.session.give_item("host", "pistol", 1)
	app.session.players["host"].inventory.magazines["pistol"] = 12
	app.session._cooldowns.erase("host")
	player.equip("pistol")
	var enemy := app.spawns.spawn_enemy_at("zombie", Vector3.ZERO, "qa-crosshair")
	enemy.set_physics_process(false)
	enemy.global_position = aim_from + aim_dir * 8.0 - Vector3.UP * 0.9
	await physics_frame
	var before: float = enemy.hp
	app._perform_attack(player, {"weapon": "pistol", "origin": aim_from, "direction": aim_dir})
	check(enemy.hp < before, "FPS aim shot from the muzzle hits the crosshair target")
	app.spawns.enemies.erase(enemy.entity_id)
	enemy.queue_free()
	player.equip("knife")
	player.touch_buttons = {}
	player._physics_process(1.0 / 60.0)
	check(not player.aiming and not player.fps_view.visible and not player.visual.first_person_hidden, "exiting FPS aim restores third-person view")
	var inventory: InventoryModel = app.session.players["host"].inventory
	inventory.remove_item("pistol", inventory.count_item("pistol"))
	inventory.magazines.erase("pistol")
	app.session._cooldowns.erase("host")


func _check_coop_sync(player: SurvivorController) -> void:
	# 1. Two heroes touching do not collide, climb, or shake.
	app.session.players["partner"] = PlayerState.new("partner", "Parceiro", "male")
	var partner := SurvivorController.new()
	app.add_child(partner)
	partner.position = Vector3(2.0, ForestWorld.ROAD_SURFACE_Y + 0.05, 196.0)
	partner.setup("partner", "male", false, true, app.session, app.world)
	partner.set_physics_process(false)
	player.global_position = Vector3(2.0, ForestWorld.ROAD_SURFACE_Y + 0.05, 198.0)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.touch_move = Vector2(0, -1)
	player.touch_buttons = {}
	var start_y := player.global_position.y
	var max_y_jump := 0.0
	for i in 55:
		player._physics_process(1.0 / 60.0)
		max_y_jump = maxf(max_y_jump, absf(player.global_position.y - start_y))
	player.touch_move = Vector2.ZERO
	check(player.global_position.z < partner.global_position.z - 0.5 and max_y_jump < 0.25, "heroes touching pass cleanly without climbing or shaking (z %.2f, dy %.2f)" % [player.global_position.z, max_y_jump])
	# 2. Remote input applies yaw so walking forward follows client camera facing, not world north.
	partner.global_position = Vector3(2.0, ForestWorld.ROAD_SURFACE_Y + 0.05, 196.0)
	partner.velocity = Vector3.ZERO
	partner.set_remote_input({"move": [0.0, -1.0], "yaw": -PI * 0.5, "pitch": 0.0, "held": {}, "just": ["jump"]})
	var p_before := partner.global_position
	for i in 25:
		partner._physics_process(1.0 / 60.0)
	check(partner.global_position.x > p_before.x + 0.4, "remote input yaw steers authoritative movement (dx %.2f)" % (partner.global_position.x - p_before.x))
	# 3. Client input_packet preserves yaw/pitch and accumulates jump across multiple ticks.
	var old_auth := player.is_authority
	player.is_authority = false
	player.yaw = 1.25
	player.pitch = -0.2
	player.touch_buttons = {"just_jump": true}
	player._physics_process(1.0 / 60.0)
	player.touch_buttons = {}
	player._physics_process(1.0 / 60.0)
	var pkt := player.input_packet()
	check(absf(float(pkt.get("yaw", 0.0)) - 1.25) < 0.01 and "jump" in pkt.get("just", []), "client input packet preserves yaw and queued jump")
	# 4. Local client apply_snapshot reconciles position without clobbering local aiming/facing.
	player.aiming = true
	player.visual.rotation.y = 1.25
	player.apply_snapshot({"position": [10.0, 0.0, 190.0], "yaw": 0.0, "aiming": false, "flashlight": false})
	check(player.aiming and absf(player.visual.rotation.y - 1.25) < 0.01 and player.has_network_target, "local client snapshot does not clobber aim or facing")
	player.is_authority = old_auth
	player.has_network_target = false
	player.aiming = false
	# 5. Authoritative forgiving firearm hit lands on slightly-offset enemy (Wi-Fi motion tolerance).
	app.session.give_item("host", "pistol", 1)
	app.session.players["host"].inventory.magazines["pistol"] = 12
	app.session._cooldowns.erase("host")
	player.equip("pistol")
	var mover := app.spawns.spawn_enemy_at("zombie", player.global_position + Vector3(0.48, 0.0, -7.0), "qa-coop-hit")
	mover.set_physics_process(false)
	await physics_frame
	var mover_hp := mover.hp
	app._perform_attack(player, {"weapon": "pistol", "origin": player.global_position + Vector3.UP * 1.4, "direction": Vector3(0.0, -0.04, -1.0).normalized()})
	check(mover.hp < mover_hp, "authoritative shot registers reliably on slightly-offset moving monster")
	app.spawns.enemies.erase(mover.entity_id)
	mover.queue_free()
	# 6. Co-op second player spawn always sits above rendered terrain (never buried on sloped seeds).
	var p2_spawn := app.world.player_spawn_position(1)
	var p2_ground := app.world.surface_height_at(p2_spawn.x, p2_spawn.z)
	check(p2_spawn.y >= p2_ground + 0.05 and not app.world._near_tree(p2_spawn.x, p2_spawn.z, 0.8), "co-op player 2 spawn sits above ground and clear of trees (dy %.2f)" % (p2_spawn.y - p2_ground))
	# 7. safe_position() avoids tree trunks across repeated respawn samples.
	var tree_clear := true
	for _s in 30:
		var rp := app.world.safe_position(app.world.safe_spawn, 10.0, 60.0)
		if app.world._near_tree(rp.x, rp.z, 0.9):
			tree_clear = false
			break
	check(tree_clear, "respawn safe_position avoids tree trunks")
	# 8. Anti-burial recovery rescues a survivor immediately if pushed below terrain.
	var bury_pos := Vector3(-40.0, app.world.surface_height_at(-40.0, 25.0) - 2.0, 25.0)
	partner.global_position = bury_pos
	partner.velocity = Vector3(0.0, -5.0, 0.0)
	partner._recover_from_terrain()
	check(partner.global_position.y >= app.world.surface_height_at(-40.0, 25.0), "anti-burial recovery lifts survivor above terrain")
	# 9. Remote posture sync converges directly to desired stance and prone in cabin corner can stand/move out.
	var cabin_pt: Vector2 = ForestWorld.CABIN_POINTS[0]
	var cabin_y := app.world.surface_height_at(cabin_pt.x, cabin_pt.y)
	partner.global_position = Vector3(cabin_pt.x + 2.9, cabin_y + 0.05, cabin_pt.y - 2.6)
	partner.velocity = Vector3.ZERO
	partner.set_remote_input({"move": [0.0, 0.0], "yaw": 0.0, "pitch": 0.0, "posture": "prone", "held": {}, "just": []})
	partner._physics_process(1.0 / 60.0)
	var became_prone := partner.prone
	partner.set_remote_input({"move": [-1.0, 1.0], "yaw": 0.0, "pitch": 0.0, "posture": "stand", "held": {}, "just": []})
	var corner_start := partner.global_position
	for _i in 35:
		partner._physics_process(1.0 / 60.0)
	check(became_prone and not partner.prone and corner_start.distance_to(partner.global_position) > 0.6, "remote posture sync works and survivor cannot get trapped prone in cabin corner")
	partner.queue_free()
	app.session.players.erase("partner")
	player.equip("knife")
	var inv: InventoryModel = app.session.players["host"].inventory
	inv.remove_item("pistol", inv.count_item("pistol"))
	inv.magazines.erase("pistol")
	app.session._cooldowns.erase("host")


func _ground_y(from: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 16.0, 1)
	var hit := app.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty(): return -999.0
	return hit.position.y


func _capsule_clear(from: Vector3, to: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.75
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, from)
	params.collision_mask = 1
	params.motion = to - from
	var fraction: PackedFloat32Array = app.get_world_3d().direct_space_state.cast_motion(params)
	return fraction.size() == 2 and fraction[0] > 0.98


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
	# Simulated missed Android touch-up: pressing same finger index again recovers stick instead of locking.
	_touch_event(touch, 7, left, true)
	_drag_event(touch, 7, left + Vector2(45, 0))
	_touch_event(touch, 7, left + Vector2(10, 0), true)
	_drag_event(touch, 7, left + Vector2(55, 0))
	check(touch.move.x > 0.4, "touch stick recovers if Android misses a finger release")
	_touch_event(touch, 7, left, false)
	_touch_event(touch, 2, right, false)
	_touch_event(touch, 3, positions["attack"], false)
	check(touch.consume_look() == Vector2.ZERO and not touch.buttons.get("attack", false), "touch release")
	touch.buttons["just_attack"] = false
	_touch_event(touch, 5, positions["aim"], true)
	_touch_event(touch, 5, positions["aim"], false)
	check(touch.buttons.get("aim", false), "aim toggles on")
	var touch_player: SurvivorController = app.controllers["host"]
	touch_player.touch_buttons = touch.buttons
	touch_player._physics_process(1.0 / 60.0)
	check(touch_player.aiming and touch_player.fps_view.visible and touch_player.visual.first_person_hidden, "Android touch aim enters FPS view")
	_touch_event(touch, 5, positions["aim"], true)
	_touch_event(touch, 5, positions["aim"], false)
	check(not touch.buttons.get("aim", false), "aim toggles off")
	touch_player.touch_buttons = touch.buttons
	touch_player._physics_process(1.0 / 60.0)
	check(not touch_player.aiming and not touch_player.fps_view.visible and not touch_player.visual.first_person_hidden, "Android touch aim release returns to third person")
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
