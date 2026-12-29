extends SceneTree
## Reproducible performance benchmark and deterministic N1a/N1b/N1c capture harness.
## Compatible with both Version A (original) and Version B (upgraded) without altering gameplay rules.

const TEST_VERSION := "2.1-n1"

var app: GameApp
var seconds := 60.0
var warmup_seconds := 15.0
var report_path := "reports/performance-windows.json"
var route := "full"
var world_seed := 7419
var quality := "medium"
var variant_label := "unknown"
var git_commit := ""
var render_scale_override := -1.0
var fps_limit_override := 0
var vsync_override := -1
var clean_hud := false
var movie_mode := false
var screenshot_dir := ""
var feature_overrides: Dictionary = {}

var _phase := "boot"  # boot -> warmup -> measure -> done
var _load_start_msec := 0
var _load_time_ms := 0.0
var _phase_elapsed := 0.0
var _measure_start_usec := 0
var _previous_usec := 0
var _discard_first := true
var _frames: Array[int] = []
var _draw_calls_sum := 0.0
var _draw_calls_max := 0.0
var _primitives_sum := 0.0
var _primitives_max := 0.0
var _vram_max := 0.0
var _mem_max := 0.0
var _frames_over_33 := 0
var _frames_over_50 := 0
var _segment := ""
var _shot_fired := false
var _shot_fired_2 := false
var _shot_frames_saved: Dictionary = {}
var _qa_enemy: EnemyActor
var _qa_vehicles: Array = []
var _finished := false


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="): seconds = maxf(1.0, float(arg.trim_prefix("--seconds=")))
		elif arg.begins_with("--warmup="): warmup_seconds = maxf(0.0, float(arg.trim_prefix("--warmup=")))
		elif arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
		elif arg.begins_with("--route="): route = arg.trim_prefix("--route=")
		elif arg.begins_with("--seed="): world_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--quality="): quality = arg.trim_prefix("--quality=")
		elif arg.begins_with("--variant="): variant_label = arg.trim_prefix("--variant=")
		elif arg.begins_with("--commit="): git_commit = arg.trim_prefix("--commit=")
		elif arg.begins_with("--render-scale="): render_scale_override = float(arg.trim_prefix("--render-scale="))
		elif arg.begins_with("--fps-limit="): fps_limit_override = int(arg.trim_prefix("--fps-limit="))
		elif arg.begins_with("--vsync="): vsync_override = int(arg.trim_prefix("--vsync="))
		elif arg == "--clean": clean_hud = true
		elif arg == "--movie": movie_mode = true
		elif arg.begins_with("--screenshots="): screenshot_dir = arg.trim_prefix("--screenshots=")
		elif arg.begins_with("--feature="):
			var kv := arg.trim_prefix("--feature=").split("=", true, 1)
			if kv.size() == 2:
				feature_overrides[kv[0]] = kv[1]
	_run.call_deferred()


func _run() -> void:
	_load_start_msec = Time.get_ticks_msec()
	if vsync_override >= 0 and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_override == 1 else DisplayServer.VSYNC_DISABLED)
	app = GameApp.new()
	root.add_child(app)
	app.settings.values["tutorial_seen"] = true
	app.settings.values["fullscreen"] = false
	if vsync_override >= 0:
		app.settings.values["vsync"] = (vsync_override == 1)
	app.settings.values["quality"] = quality
	if render_scale_override > 0.0:
		app.settings.values["render_scale"] = clampf(render_scale_override, 0.5, 1.0)
	if fps_limit_override > 0:
		app.settings.values["fps_limit"] = fps_limit_override
	elif not movie_mode:
		app.settings.values["fps_limit"] = 0
	app.settings.apply()
	if not movie_mode:
		Engine.max_fps = fps_limit_override
	if not feature_overrides.is_empty() and app.has_method("set_qa_feature_overrides"):
		app.call("set_qa_feature_overrides", feature_overrides)
	var rules := MatchRules.defaults()
	rules["ranked"] = false
	rules["season"] = "autumn"
	rules["start_hour"] = 13.5
	app._start_match(world_seed, rules, [{"id": "host", "name": "PerformanceQA", "character": "female", "connected": true}])
	if clean_hud and is_instance_valid(app.ui) and is_instance_valid(app.ui.root):
		app.ui.root.hide()
	if is_instance_valid(app.ui) and is_instance_valid(app.ui.hud) and not clean_hud:
		app.ui.hud.show_fps = true
	if app.controllers.has("host"):
		var player: SurvivorController = app.controllers["host"]
		player.set_physics_process(false)
		app.session.players["host"].invulnerable_left = 99999.0
	if not feature_overrides.is_empty():
		_apply_feature_overrides()
	_setup_route_initial()
	# Let the scene settle 3 frames so load time measures real cold-to-first-frame readiness.
	for _i in 3:
		await process_frame
	_load_time_ms = float(Time.get_ticks_msec() - _load_start_msec)
	if warmup_seconds > 0.0 and not movie_mode:
		_phase = "warmup"
		_phase_elapsed = 0.0
	else:
		_begin_measure()
	print("PERFORMANCE_START route=", route, " seed=", world_seed, " quality=", quality, " warmup=", warmup_seconds, " seconds=", seconds, " load_ms=", snappedf(_load_time_ms, 0.1))


func _apply_feature_overrides() -> void:
	if app.world and app.world.has_method("apply_feature_overrides"):
		app.world.call("apply_feature_overrides", feature_overrides)
	if app.environment and app.environment.has_method("apply_feature_overrides"):
		app.environment.call("apply_feature_overrides", feature_overrides)
	if app.has_method("apply_feature_overrides"):
		app.call("apply_feature_overrides", feature_overrides)


func _setup_route_initial() -> void:
	if route == "default":
		return
	var seg := "n1a" if route == "full" else route
	_enter_segment(seg)


func _begin_measure() -> void:
	_phase = "measure"
	_phase_elapsed = 0.0
	_discard_first = true
	_frames.clear()
	_shot_frames_saved.clear()
	_setup_route_initial()
	_measure_start_usec = Time.get_ticks_usec()
	_previous_usec = _measure_start_usec


func _process(delta: float) -> bool:
	if _finished or _phase == "boot":
		return false
	var step_dt := (1.0 / 30.0) if movie_mode else clampf(delta, 0.001, 0.1)
	if _phase == "warmup":
		_phase_elapsed += step_dt
		_drive_route(fposmod(_phase_elapsed, 60.0), step_dt)
		if _phase_elapsed >= warmup_seconds:
			_begin_measure()
		return false
	if _phase == "measure":
		var now := Time.get_ticks_usec()
		if _discard_first:
			_discard_first = false
			_measure_start_usec = now
			_previous_usec = now
		else:
			var dt_usec := now - _previous_usec
			_previous_usec = now
			_frames.append(dt_usec)
			if dt_usec > 33330: _frames_over_33 += 1
			if dt_usec > 50000: _frames_over_50 += 1
			var dc := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			var prim := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
			var mem := Performance.get_monitor(Performance.MEMORY_STATIC)
			_draw_calls_sum += dc
			_draw_calls_max = maxf(_draw_calls_max, dc)
			_primitives_sum += prim
			_primitives_max = maxf(_primitives_max, prim)
			_vram_max = maxf(_vram_max, vram)
			_mem_max = maxf(_mem_max, mem)
		_phase_elapsed += step_dt
		_drive_route(_phase_elapsed, step_dt)
		if screenshot_dir != "":
			_maybe_screenshot(_phase_elapsed)
		var wall_elapsed := float(Time.get_ticks_usec() - _measure_start_usec) / 1_000_000.0
		var done := (_phase_elapsed >= seconds) if movie_mode else (wall_elapsed >= seconds)
		if done:
			_finish(wall_elapsed)
	return false


func _drive_route(t: float, dt: float) -> void:
	if route == "default" or app == null or not app.controllers.has("host"):
		return
	var seg := route
	var local_t := t
	if route == "full":
		var cycle := fposmod(t, 60.0)
		if cycle < 20.0:
			seg = "n1a"
			local_t = cycle
		elif cycle < 40.0:
			seg = "n1b"
			local_t = cycle - 20.0
		else:
			seg = "n1c"
			local_t = cycle - 40.0
	if seg != _segment:
		_enter_segment(seg)
	match seg:
		"n1a": _tick_n1a(local_t, dt)
		"n1b": _tick_n1b(local_t, dt)
		"n1c": _tick_n1c(local_t, dt)


func _clear_qa_extras() -> void:
	if is_instance_valid(_qa_enemy):
		app.spawns.enemies.erase(_qa_enemy.entity_id)
		_qa_enemy.queue_free()
		_qa_enemy = null
	for car in _qa_vehicles:
		if is_instance_valid(car):
			car.queue_free()
	_qa_vehicles.clear()


func _enter_segment(seg: String) -> void:
	_segment = seg
	_shot_fired = false
	_shot_fired_2 = false
	_clear_qa_extras()
	var player: SurvivorController = app.controllers["host"]
	player.aiming = false
	player.crouched = false
	player.prone = false
	player.set_flashlight(false)
	player.equip("knife")
	player._sync_aim_view(1.0)
	match seg:
		"n1a":
			# N1a: Road into forest, daytime, clear/partly cloudy, passing vehicle.
			app.session.clock.hours = 14.2
			app.session.clock.season = "autumn"
			app.session.clock.force_weather_for_qa("partly_cloudy")
			app.session.clock.weather_transition = 1.0
			if app.environment:
				app.environment.update_from_clock(app.session.clock, 1.0, player.global_position)
			var start_pos := Vector3(3.2, ForestWorld.ROAD_SURFACE_Y + 0.05, 42.0)
			player.global_position = start_pos
			player.yaw = 0.05
			player.pitch = -0.14
			player.visual.rotation.y = 0.05
			if app.traffic:
				for i in 3:
					var car := VehicleActor.new()
					app.traffic.add_child(car)
					var lane := -1 if i % 2 == 0 else 1
					car.setup("qa-n1a-car-%d" % i, lane, [0, 4, 5][i], 7419 + i * 19, i * 2)
					car.is_authority = false
					car.position = Vector3(VehicleActor.lane_x(lane, [0, 4, 5][i]), VehicleActor.road_height(), 10.0 - i * 22.0 if lane < 0 else -50.0 + i * 26.0)
					_qa_vehicles.append(car)
		"n1b":
			# N1b: River bridge & bank during heavy rain, late afternoon.
			app.session.clock.hours = 16.5
			app.session.clock.season = "autumn"
			app.session.clock.force_weather_for_qa("heavy_rain")
			app.session.clock.weather_transition = 1.0
			if app.environment:
				app.environment.update_from_clock(app.session.clock, 1.0, Vector3(-164.0, 1.2, 60.0))
			var bx := -161.0
			var by := app.world.surface_height_at(bx, 60.0) + 0.05
			player.global_position = Vector3(bx, by, 60.0)
			player.yaw = PI * 0.5
			player.pitch = -0.18
			player.visual.rotation.y = PI * 0.5
		"n1c":
			# N1c: Cabin at night, flashlight on, FPS aim + real shots + back to 3rd person + creature.
			app.session.clock.hours = 22.5
			app.session.clock.season = "autumn"
			app.session.clock.force_weather_for_qa("fog")
			app.session.clock.weather_transition = 1.0
			app.session.give_item("host", "pistol", 1)
			app.session.give_item("host", "ammo_9mm", 24)
			app.session.players["host"].inventory.magazines["pistol"] = 12
			player.equip("pistol")
			var cabin: Vector2 = ForestWorld.CABIN_POINTS[0]  # (-32, -22)
			var start_p := Vector3(cabin.x + 1.0, app.world.surface_height_at(cabin.x + 1.0, cabin.y + 13.0) + 0.05, cabin.y + 13.0)
			player.global_position = start_p
			player.yaw = 0.05
			player.pitch = -0.10
			player.visual.rotation.y = 0.05
			player.set_flashlight(true)
			if app.environment:
				app.environment.update_from_clock(app.session.clock, 1.0, start_p)
			if app.spawns:
				var epos := Vector3(cabin.x - 1.2, app.world.surface_height_at(cabin.x - 1.2, cabin.y + 5.2), cabin.y + 5.2)
				_qa_enemy = app.spawns.spawn_enemy_at("zombie", epos, "qa-n1c-enemy")
				if _qa_enemy:
					_qa_enemy.set_physics_process(false)
					_qa_enemy.hp = 120.0
					_qa_enemy.max_hp = 120.0
					_qa_enemy.visual.rotation.y = PI


func _tick_n1a(t: float, dt: float) -> void:
	var player: SurvivorController = app.controllers["host"]
	# Phase 0..7s: run down the road watching vehicles pass; 7..20s: turn left into the forest crossing clutter & tree cells.
	var pos: Vector3
	var target_yaw: float
	var target_pitch: float
	if t < 7.0:
		var u := t / 7.0
		pos = Vector3(lerpf(3.2, -5.0, smoothstep(0.45, 1.0, u)), 0.0, lerpf(42.0, 12.0, u))
		target_yaw = lerpf(0.05, 0.42, smoothstep(0.35, 1.0, u))
		target_pitch = lerpf(-0.14, -0.10, u)
	else:
		var u := (t - 7.0) / 13.0
		pos = Vector3(lerpf(-5.0, -56.0, u), 0.0, lerpf(12.0, -34.0, u))
		target_yaw = 0.42 + sin(u * PI * 2.0) * 0.48
		target_pitch = -0.12 + sin(u * PI * 3.0) * 0.06
	pos.y = app.world.surface_height_at(pos.x, pos.z) + 0.04
	var delta_pos := pos - player.global_position
	player.global_position = pos
	player.velocity = delta_pos / maxf(dt, 0.001)
	player.yaw = target_yaw
	player.pitch = target_pitch
	if Vector2(delta_pos.x, delta_pos.z).length() > 0.005:
		player.visual.rotation.y = lerp_angle(player.visual.rotation.y, atan2(-delta_pos.x, -delta_pos.z), 1.0 - exp(-10.0 * dt))
	player.visual.locomotion(false, dt)
	player._sync_aim_view(dt)
	player._orient_flashlight()
	for i in _qa_vehicles.size():
		var car: VehicleActor = _qa_vehicles[i]
		if is_instance_valid(car):
			car.global_position.z += car.direction * car.cruise * dt
			if absf(car.global_position.z) > 140.0:
				car.global_position.z = -car.direction * 90.0
			for wheel in car.wheels:
				wheel.rotate_x(car.cruise * dt / 0.4)


func _tick_n1b(t: float, dt: float) -> void:
	var player: SurvivorController = app.controllers["host"]
	# Walk from east bank (-161, 60) across the bridge (-175, 60) to west bank (-191, 60), looking at water and ground.
	var u := clampf(t / 20.0, 0.0, 1.0)
	var x := lerpf(-161.0, -191.0, u)
	var z := 60.0 + sin(u * PI * 2.0) * 0.45
	var y: float
	if x > -185.6 and x < -164.8:
		y = 0.50  # bridge deck surface (planks at y=0.4, thickness=0.16)
	else:
		var bank_y := app.world.surface_height_at(x, z) + 0.04
		var edge_dist := minf(absf(x - (-185.6)), absf(x - (-164.8)))
		y = lerpf(0.50, maxf(bank_y, -0.35), smoothstep(0.0, 2.5, edge_dist))
	var pos := Vector3(x, y, z)
	var delta_pos := pos - player.global_position
	player.global_position = pos
	player.velocity = delta_pos / maxf(dt, 0.001)
	# Pan to look down the river while on the bridge (t=5..14s), then dip toward wet shoreline/ground (t=14..20s).
	if t < 5.0:
		player.yaw = lerpf(PI * 0.5, PI * 0.5 - 0.55, t / 5.0)
		player.pitch = lerpf(-0.16, -0.28, t / 5.0)
	elif t < 13.0:
		var m := (t - 5.0) / 8.0
		player.yaw = lerpf(PI * 0.5 - 0.55, PI * 0.5 + 0.55, m)
		player.pitch = lerpf(-0.28, -0.36, sin(m * PI))
	else:
		var m := (t - 13.0) / 7.0
		player.yaw = lerpf(PI * 0.5 + 0.55, PI * 0.5 - 0.15, m)
		player.pitch = lerpf(-0.22, -0.45, sin(m * PI * 0.7))
	if Vector2(delta_pos.x, delta_pos.z).length() > 0.005:
		player.visual.rotation.y = lerp_angle(player.visual.rotation.y, atan2(-delta_pos.x, -delta_pos.z), 1.0 - exp(-10.0 * dt))
	player.visual.locomotion(false, dt)
	player._sync_aim_view(dt)
	player._orient_flashlight()


func _tick_n1c(t: float, dt: float) -> void:
	var player: SurvivorController = app.controllers["host"]
	var cabin: Vector2 = ForestWorld.CABIN_POINTS[0]  # (-32, -22)
	var pos: Vector3
	var want_aim := false
	if t < 6.0:
		var u := t / 6.0
		pos = Vector3(lerpf(cabin.x + 1.0, cabin.x + 0.2, u), 0.0, lerpf(cabin.y + 13.0, cabin.y + 8.5, u))
		player.yaw = lerpf(0.05, 0.14, u)
		player.pitch = lerpf(-0.10, -0.06, u)
	elif t < 13.0:
		# Aim in first person and fire two controlled shots at the creature outside the cabin.
		want_aim = true
		var u := (t - 6.0) / 7.0
		pos = Vector3(lerpf(cabin.x + 0.2, cabin.x - 0.3, u), 0.0, lerpf(cabin.y + 8.5, cabin.y + 7.2, u))
		if is_instance_valid(_qa_enemy):
			var to_e := (_qa_enemy.global_position + Vector3.UP * 1.42) - (pos + Vector3.UP * 1.52)
			player.yaw = atan2(-to_e.x, -to_e.z)
			player.pitch = clampf(asin(clampf(to_e.normalized().y, -0.8, 0.8)), -0.6, 0.6)
		if t >= 8.2 and not _shot_fired:
			_shot_fired = true
			app.session._cooldowns.erase("host")
			var dir := -player.camera.global_basis.z if player.camera else -player.visual.global_basis.z
			var orig := player.camera.global_position if player.camera else pos + Vector3.UP * 1.5
			app._perform_attack(player, {"weapon": "pistol", "origin": orig, "direction": dir})
		if t >= 10.6 and not _shot_fired_2:
			_shot_fired_2 = true
			app.session._cooldowns.erase("host")
			var dir := -player.camera.global_basis.z if player.camera else -player.visual.global_basis.z
			var orig := player.camera.global_position if player.camera else pos + Vector3.UP * 1.5
			app._perform_attack(player, {"weapon": "pistol", "origin": orig, "direction": dir})
	else:
		# Return to 3rd person, step closer to the cabin doorway & campfire light.
		var u := (t - 13.0) / 7.0
		pos = Vector3(lerpf(cabin.x - 0.3, cabin.x + 2.8, u), 0.0, lerpf(cabin.y + 7.2, cabin.y + 5.0, u))
		player.yaw = lerpf(0.14, 0.42, u)
		player.pitch = lerpf(-0.08, -0.14, u)
	pos.y = app.world.surface_height_at(pos.x, pos.z) + 0.04
	var delta_pos := pos - player.global_position
	player.global_position = pos
	player.velocity = delta_pos / maxf(dt, 0.001)
	player.aiming = want_aim
	if want_aim:
		player.visual.rotation.y = player.yaw
	elif Vector2(delta_pos.x, delta_pos.z).length() > 0.005:
		player.visual.rotation.y = lerp_angle(player.visual.rotation.y, atan2(-delta_pos.x, -delta_pos.z), 1.0 - exp(-10.0 * dt))
	player.visual.locomotion(want_aim, dt)
	player._sync_aim_view(dt)
	player._orient_flashlight()
	if is_instance_valid(_qa_enemy) and _qa_enemy.state != "dead":
		_qa_enemy.global_position.x = cabin.x - 1.2 + sin(t * 0.9) * 0.85
		_qa_enemy.global_position.y = app.world.surface_height_at(_qa_enemy.global_position.x, _qa_enemy.global_position.z)
		_qa_enemy.visual.locomotion(false, dt)


func _maybe_screenshot(t: float) -> void:
	var marks := [
		["n1a_road", 3.5],
		["n1a_forest", 14.0],
		["n1b_bridge", 28.5],
		["n1b_bank", 36.5],
		["n1c_night_3p", 43.5],
		["n1c_night_fps", 49.0],
		["n1c_night_cabin", 57.5],
	]
	if route == "n1a":
		marks = [["n1a_road", 3.5], ["n1a_forest", 14.0]]
	elif route == "n1b":
		marks = [["n1b_bridge", 8.5], ["n1b_bank", 16.5]]
	elif route == "n1c":
		marks = [["n1c_night_3p", 3.5], ["n1c_night_fps", 9.0], ["n1c_night_cabin", 17.5]]
	for m in marks:
		var label: String = m[0]
		var target_t: float = m[1]
		if not _shot_frames_saved.has(label) and t >= target_t:
			_shot_frames_saved[label] = true
			_save_shot(label)


func _save_shot(label: String) -> void:
	DirAccess.make_dir_recursive_absolute(screenshot_dir)
	var image := root.get_texture().get_image()
	if image != null:
		var file_path := screenshot_dir.path_join(label + ".png")
		image.save_png(file_path)
		print("QA_SHOT ", file_path)


func _finish(wall_elapsed: float) -> void:
	_finished = true
	_phase = "done"
	_frames.sort()
	var sum := 0
	for frame in _frames: sum += frame
	var n := maxi(1, _frames.size())
	var actual_seconds := maxf(0.001, wall_elapsed)
	var adapter_name := RenderingServer.get_video_adapter_name()
	var adapter_vendor := RenderingServer.get_video_adapter_vendor()
	var device_str := "indisponível"
	if not adapter_name.is_empty():
		device_str = adapter_name if adapter_vendor.is_empty() or adapter_name.contains(adapter_vendor) else "%s (%s)" % [adapter_name, adapter_vendor]
	var render_method := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "indisponível"))
	var out_size := Vector2i(root.size)
	var scale_3d := root.scaling_3d_scale
	var internal_size := Vector2i(roundi(out_size.x * scale_3d), roundi(out_size.y * scale_3d))
	var p50 := _percentile(0.50)
	var p95 := _percentile(0.95)
	var p99 := _percentile(0.99)
	var avg_us := sum / n
	var result := {
		"test_version": TEST_VERSION,
		"variant": variant_label,
		"git_commit": git_commit,
		"route": route,
		"seed": world_seed,
		"quality": quality,
		"feature_overrides": feature_overrides,
		"warmup_seconds": warmup_seconds,
		"requested_seconds": seconds,
		"seconds": snappedf(actual_seconds, 0.001),
		"frames": _frames.size(),
		"fps_average": snappedf(float(_frames.size()) / actual_seconds, 0.01),
		"frame_us_p50": p50,
		"frame_us_p95": p95,
		"frame_us_p99": p99,
		"frame_us_average": avg_us,
		"frame_ms_p50": snappedf(float(p50) / 1000.0, 0.01),
		"frame_ms_p95": snappedf(float(p95) / 1000.0, 0.01),
		"frame_ms_p99": snappedf(float(p99) / 1000.0, 0.01),
		"frame_ms_average": snappedf(float(avg_us) / 1000.0, 0.01),
		"frames_over_33_33ms": _frames_over_33,
		"frames_over_50ms": _frames_over_50,
		"load_time_ms": snappedf(_load_time_ms, 0.1),
		"memory_static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"memory_static_max_bytes": _mem_max,
		"video_mem_used_bytes": _vram_max,
		"draw_calls_avg": snappedf(_draw_calls_sum / float(n), 0.1),
		"draw_calls_max": int(_draw_calls_max),
		"primitives_avg": snappedf(_primitives_sum / float(n), 0.1),
		"primitives_max": int(_primitives_max),
		"clutter_instances": app.world.clutter.instance_count() if app and app.world and app.world.clutter else 0,
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"rendering": render_method,
		"display_driver": DisplayServer.get_name(),
		"device": device_str,
		"resolution_output": "%dx%d" % [out_size.x, out_size.y],
		"resolution_internal": "%dx%d" % [internal_size.x, internal_size.y],
		"render_scale": snappedf(scale_3d, 0.01),
		"window_mode": DisplayServer.window_get_mode() if DisplayServer.get_name() != "headless" else -1,
		"vsync": DisplayServer.window_get_vsync_mode() if DisplayServer.get_name() != "headless" else -1,
		"fps_limit": Engine.max_fps,
		"headless": DisplayServer.get_name() == "headless",
	}
	var global_report := ProjectSettings.globalize_path(report_path) if report_path.begins_with("res://") or report_path.begins_with("user://") else report_path
	DirAccess.make_dir_recursive_absolute(global_report.get_base_dir())
	var f := FileAccess.open(global_report, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(result, "\t"))
		f.close()
	print("PERFORMANCE_RESULT ", JSON.stringify(result))
	_clear_qa_extras()
	app.audio.stop_all()
	app.queue_free()
	for _i in 10: await process_frame
	quit()


func _percentile(value: float) -> int:
	if _frames.is_empty(): return 0
	return _frames[mini(_frames.size() - 1, floori((_frames.size() - 1) * value))]
