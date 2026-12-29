class_name GameApp
extends Node3D

var settings: SettingsStore
var history: HistoryStore
var network: NetworkSession
var ui: GameUI
var audio: AudioDirector
var session: GameSession
var world: ForestWorld
var environment: EnvironmentDirector
var spawns: SpawnDirector
var traffic: TrafficDirector
var controllers: Dictionary = {}
var pickups: Dictionary = {}
var local_id := "host"
var _last_rules: Dictionary = {}
var _participants: Array = []
var _last_seed := 0
var _input_left := 0.0
var _snapshot_left := 0.0
var _sequence := 0
var _disconnected: Dictionary = {}
var _combat_rng := RandomNumberGenerator.new()
var _spectator: Camera3D
var _capture_path := ""
var _network_message := ""
var _host_lost_msec := 0
var _reconnect_retry_left := 0.0
var _last_items_signature := ""
var _last_inventory_signatures: Dictionary = {}
const ITEM_SOUNDS := {"medkit": "medkit", "bandage": "bandage", "water": "drink", "fruit": "eat", "canned_food": "eat", "cooked_meat": "eat", "raw_meat": "eat"}
const MONSTER_TINT := {"zombie": Color("7fd36b"), "vampire": Color("ff3048"), "witch": Color("b46bff"), "werewolf": Color("ffb347")}
var _enemy_audio: Dictionary = {}
var _animal_states: Dictionary = {}
var _step_distance: Dictionary = {}
var _step_last: Dictionary = {}
var _player_hp: Dictionary = {}
var _qa_feature_overrides: Dictionary = {}
var _dynres_cooldown := 0.0
var _dynres_avg_ms := 16.67
var _warmup_done := false


func set_qa_feature_overrides(overrides: Dictionary) -> void:
	_qa_feature_overrides = overrides.duplicate(true)
	if overrides.has("pooling"):
		Vfx.pooling_enabled = str(overrides["pooling"]) != "0"


func apply_feature_overrides(overrides: Dictionary) -> void:
	set_qa_feature_overrides(overrides)
	if overrides.has("volumetric_beam"):
		var on := str(overrides["volumetric_beam"]) != "0"
		for c in controllers.values():
			if is_instance_valid(c):
				c.volumetric_beam_enabled = on
	if overrides.has("dynamic_resolution"):
		settings.values["dynamic_resolution"] = str(overrides["dynamic_resolution"]) == "1"


func _ready() -> void:
	get_tree().auto_accept_quit = false
	InputBindings.configure({}, InputBindings.is_touch_device())
	settings = SettingsStore.new()
	add_child(settings)
	settings.apply()
	InputBindings.configure(settings.values.get("key_bindings", {}), InputBindings.is_touch_device())
	history = HistoryStore.new()
	add_child(history)
	audio = AudioDirector.new()
	add_child(audio)
	settings.apply()
	network = NetworkSession.new()
	add_child(network)
	ui = GameUI.new()
	ui.settings = settings.values
	ui.history = history
	ui.audio = audio
	add_child(ui)
	_connect_ui()
	_connect_network()
	ui.show_menu()
	_read_qa_args()


func _connect_ui() -> void:
	ui.start_solo.connect(func(character: String, rules: Dictionary):
		_last_seed = _new_seed()
		_last_rules = rules
		_participants = [{"id": "host", "name": settings.values["profile_name"], "character": character, "connected": true}]
		_start_match(_last_seed, rules, _participants)
	)
	ui.host_lan.connect(func(profile: String, character: String, rules: Dictionary):
		ui._character = character
		_last_rules = rules
		if network.host_game("Floresta de %s" % profile, profile, character, rules) != OK: ui.show_setup("host")
	)
	ui.join_lan.connect(func(address: String, profile: String, character: String):
		ui._character = character
		network.set_meta("last_address", address)
		network.join_game(address, profile, character, network.reconnect_token)
	)
	ui.discover_requested.connect(func(): network.start_discovery())
	ui.lobby_character.connect(func(value: String): ui._character = value; network.set_character(value))
	ui.lobby_ready.connect(func(_value: bool): network.set_ready_states(not bool(network.get("ready_states").get(network.local_player_id, false))))
	ui.lobby_start.connect(func():
		if not network.start_match(_new_seed(), _last_rules): _network_message = "Os dois jogadores precisam estar prontos."
	)
	ui.pause_requested.connect(_request_pause)
	ui.resume_requested.connect(func(): get_tree().paused = false; ui.close_pause())
	ui.menu_requested.connect(_return_to_menu)
	ui.restart_requested.connect(_restart)
	ui.settings_changed.connect(_change_setting)
	ui.inventory_action.connect(_inventory_command)
	ui.export_requested.connect(func():
		var path := "user://nirwana-history-export.json"
		var result := history.export_json(path)
		print("HISTORY_EXPORT ", ProjectSettings.globalize_path(path), " result=", result)
	)
	ui.clear_history_requested.connect(func(): history.clear())
	ui.exit_requested.connect(_quit_clean)


func _connect_network() -> void:
	network.match_started.connect(_start_match)
	network.input_received.connect(_on_network_input)
	network.snapshot_received.connect(_apply_snapshot)
	network.state_received.connect(_apply_reliable_state)
	network.event_received.connect(_on_network_event)
	network.result_received.connect(_on_network_result)
	network.rooms_changed.connect(ui.update_rooms)
	network.lobby_changed.connect(func(lobby: Dictionary):
		if not network.match_active and (session == null or not session.started or session.ended):
			ui.show_lobby(lobby, network.role == "host", _network_message)
	)
	network.status_changed.connect(func(message: String):
		_network_message = message
		if is_instance_valid(ui.hud): ui.hud.notify(message)
		elif not network.match_active and not network.participants.is_empty() and (session == null or not session.started or session.ended): ui.show_lobby({"participants": network.participants, "ready": network.get("ready_states"), "ip": network.local_ip(), "port": network.port}, network.role == "host", message)
	)
	network.peer_lost.connect(_on_peer_lost)
	network.peer_reconnected.connect(_on_peer_reconnected)
	network.host_lost.connect(func():
		_host_lost_msec = Time.get_ticks_msec()
		if is_instance_valid(ui.hud): ui.hud.notify("Conexão perdida. Reconecte para continuar; o host não será migrado.")
	)


func _new_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(1, 2147483000)


func _start_match(seed_value: int, rules: Dictionary, participants: Array) -> void:
	get_tree().paused = false
	_clear_match()
	_last_seed = seed_value
	_last_rules = MatchRules.validated(rules)
	_participants = participants.duplicate(true)
	_combat_rng.seed = seed_value ^ 0x6da1
	local_id = network.local_player_id if network.role != "offline" else "host"
	session = GameSession.new()
	session.player_respawned.connect(_on_respawn)
	session.player_died.connect(_on_player_died)
	session.finished.connect(_on_finished)
	session.begin(seed_value, _last_rules, participants)
	world = ForestWorld.new()
	add_child(world)
	world.build(seed_value, settings.values["quality"], _qa_feature_overrides)
	world.apply_settings(settings.values)
	for fire in world.fire_positions:
		var emitter := Node3D.new()
		world.add_child(emitter)
		emitter.global_position = fire + Vector3.UP * 0.4
		audio.attach_loop(emitter, "fire", 2.0, 22.0)
	environment = EnvironmentDirector.new()
	add_child(environment)
	environment.build(world, settings.values["quality"], settings.values["reduce_flashes"], settings.values)
	if not _qa_feature_overrides.is_empty():
		environment.apply_feature_overrides(_qa_feature_overrides)
		world.apply_feature_overrides(_qa_feature_overrides)
	spawns = SpawnDirector.new()
	add_child(spawns)
	spawns.loot_requested.connect(func(pos: Vector3, item: String, count: int): _create_session_item(item, count, pos))
	spawns.hazard_created.connect(_create_hazard)
	traffic = TrafficDirector.new()
	add_child(traffic)
	traffic.configure(seed_value)
	var index := 0
	for participant in participants:
		var id := str(participant["id"])
		var local: bool = id == local_id
		var authority: bool = network.role != "client"
		var controller := SurvivorController.new()
		add_child(controller)
		controller.position = world.player_spawn_position(index)
		controller.setup(id, str(participant["character"]), local, authority, session, world)
		controller.sensitivity = settings.values["mouse_sensitivity"]
		controller.pad_sensitivity = settings.values["pad_sensitivity"]
		controller.fov = settings.values["fov"]
		controller.camera_smoothing = settings.values["camera_smoothing"]
		controller.reduce_shake = settings.values["reduce_shake"]
		controller.touch_mode = InputBindings.is_touch_device()
		controller.touch_sensitivity = settings.values["touch_look"]
		controller.aim_assist = settings.values["aim_assist"]
		controller.volumetric_beam_enabled = bool(settings.values.get("volumetric_beam_enabled", true))
		if _qa_feature_overrides.has("volumetric_beam"):
			controller.volumetric_beam_enabled = str(_qa_feature_overrides["volumetric_beam"]) != "0"
		controller.command.connect(_on_player_command)
		controllers[id] = controller
		index += 1
	_enemy_audio.clear()
	_animal_states.clear()
	_step_distance.clear()
	_step_last.clear()
	_player_hp.clear()
	_last_items_signature = ""
	_last_inventory_signatures.clear()
	audio.play_ui("ui_start", -6.0)
	var is_host := network.role != "client"
	spawns.is_authority = is_host
	traffic.is_authority = is_host
	spawns.configure(session, world, controllers.values())
	traffic.players = controllers.values()
	if is_host:
		for i in 7: spawns._spawn_enemy()
		for i in SpawnDirector.START_ANIMALS: spawns.spawn_animal()
		_scatter_loot()
		_snapshot_left = 0.0
	ui.show_game(session, local_id, controllers[local_id])
	if not _warmup_done and DisplayServer.get_name() != "headless":
		_warmup_done = true
		_warmup_shaders()
	DisplayServer.screen_set_keep_on(true)
	if not settings.values.get("tutorial_seen", false) and "--qa-play" not in OS.get_cmdline_user_args():
		if network.role == "offline": get_tree().paused = true
		ui.show_tutorial()
	print("MATCH_STARTED ", session.match_id, " seed=", seed_value, " role=", network.role, " players=", participants.size())


## [item, weight, min count, max count]. Weapons and ammo are common on purpose: the forest is a
## scavenger hunt, and every area the player walks into keeps some loot nearby.
const LOOT_TABLE := [
	["ammo_9mm", 14, 10, 24], ["ammo_shell", 10, 4, 8], ["ammo_rifle", 8, 4, 8], ["ammo_38", 8, 6, 12],
	["pistol", 3, 1, 1], ["revolver", 3, 1, 1], ["smg", 2, 1, 1], ["shotgun", 3, 1, 1], ["rifle", 2, 1, 1],
	["hunting_rifle", 1, 1, 1], ["machete", 3, 1, 1], ["bat", 3, 1, 1], ["axe", 2, 1, 1],
	["medkit", 3, 1, 1], ["bandage", 6, 1, 2], ["canned_food", 6, 1, 2], ["fruit", 6, 1, 3],
	["water", 6, 1, 2], ["wood", 6, 1, 3], ["battery", 4, 1, 2],
]
const LOOT_NEARBY_TARGET := 10
const LOOT_NEARBY_RADIUS := 70.0
const LOOT_CAP := 420
var _loot_rng := RandomNumberGenerator.new()
var _loot_left := 6.0


func _scatter_loot() -> void:
	_loot_rng.seed = _last_seed ^ 0x31ab
	_loot_left = 6.0
	var origin := world.safe_spawn
	var starters := [["pistol", 1], ["ammo_9mm", 24], ["bandage", 2], ["wood", 3], ["fruit", 2], ["water", 1]]
	for i in starters.size():
		var pos := Vector3(origin.x + 2.2 + i * 0.75, 0.0, origin.z + 1.4)
		pos.y = world.surface_height_at(pos.x, pos.z)
		_create_session_item(starters[i][0], starters[i][1], pos)
	for cabin in ForestWorld.CABIN_POINTS:  # every cabin hides a few supplies, often a weapon
		for k in 3:
			var at := Vector3(cabin.x + _loot_rng.randf_range(-2.2, 2.2), 0.0, cabin.y + _loot_rng.randf_range(-1.8, 1.8))
			at.y = world.surface_height_at(at.x, at.z) + 0.03
			var roll := _roll_loot()
			if k == 0 and not session.weapons.has(roll[0]): roll = [["revolver", "shotgun", "machete", "axe", "bat", "rifle"][_loot_rng.randi() % 6], 1]
			_create_session_item(roll[0], roll[1], at)
	for i in 120:
		var roll := _roll_loot()
		_create_session_item(roll[0], roll[1], world.safe_position(origin, 12.0, 260.0))


func _roll_loot() -> Array:
	var total := 0
	for row in LOOT_TABLE: total += int(row[1])
	var pick := _loot_rng.randi_range(1, total)
	for row in LOOT_TABLE:
		pick -= int(row[1])
		if pick <= 0: return [row[0], _loot_rng.randi_range(int(row[2]), int(row[3]))]
	return ["fruit", 1]


## Host only: keeps a handful of pickups around each living player so long walks still find loot.
func _top_up_loot(delta: float) -> void:
	_loot_left -= delta
	if _loot_left > 0.0: return
	_loot_left = 6.0
	if session.items.size() >= LOOT_CAP: return
	for controller in controllers.values():
		if not is_instance_valid(controller): continue
		var near := 0
		for id in session.items:
			if (session.items[id]["position"] as Vector3).distance_to(controller.global_position) < LOOT_NEARBY_RADIUS: near += 1
		for i in clampi(LOOT_NEARBY_TARGET - near, 0, 2):
			var roll := _roll_loot()
			_create_session_item(roll[0], roll[1], world.safe_position(controller.global_position, 18.0, 60.0))


func _physics_process(delta: float) -> void:
	if session == null or not session.started or session.ended: return
	if _host_lost_msec > 0:
		if Time.get_ticks_msec() - _host_lost_msec >= MatchRules.RECONNECT_GRACE_SECONDS * 1000:
			session.finish("Host desconectou", false)
			return
		_reconnect_retry_left -= delta
		if _reconnect_retry_left <= 0.0 and network.role == "client" and network.peer == null and network.has_meta("last_address"):
			_reconnect_retry_left = 2.5
			network.join_game(network.get_meta("last_address"), settings.values["profile_name"], ui._character, network.reconnect_token)
	var is_host := network.role != "client"
	if is_host:
		session.tick(delta)
		_top_up_loot(delta)
		_snapshot_left -= delta
		if network.role == "host" and _snapshot_left <= 0.0:
			_snapshot_left = 1.0 / 30.0
			_sync_reliable_state()
			network.broadcast_snapshot(_make_snapshot())
		_check_disconnected()
	else:
		_input_left -= delta
		if _input_left <= 0.0 and controllers.has(local_id):
			_input_left = 1.0 / 30.0
			_sequence += 1
			network.send_input(controllers[local_id].input_packet(), _sequence)


func _process(delta: float) -> void:
	if session == null or not session.started: return
	var camera_position: Vector3 = controllers[local_id].global_position if controllers.has(local_id) else Vector3.ZERO
	if controllers.has(local_id) and controllers[local_id].camera:
		camera_position = controllers[local_id].camera.global_position
	if environment: environment.update_from_clock(session.clock, delta, camera_position)
	if world and world.clutter: world.clutter.update_focus(camera_position)
	if traffic: traffic.set_night(session.clock.is_night(), camera_position)
	var daylight := session.clock.daylight()
	var fog_density := environment.environment.fog_density if environment and environment.environment else 0.005
	for controller in controllers.values():
		if is_instance_valid(controller):
			controller.update_flashlight_atmosphere(daylight, fog_density, settings.values["quality"])
	_update_dynamic_resolution(delta)
	if audio and not session.ended:
		var danger := _update_creature_audio(camera_position, delta)
		audio.update_world(session.clock, delta, danger, world != null and world.is_sheltered(camera_position))
		_update_footsteps(delta)
		_update_player_feedback()
		_update_vehicle_audio()
	_update_spectator(delta)
	_update_prompt()


func _request_pause() -> void:
	if network.role == "offline": get_tree().paused = true
	ui.close_inventory()
	ui.show_pause()


func _update_prompt() -> void:
	if not is_instance_valid(ui.hud) or not controllers.has(local_id): return
	var actor: SurvivorController = controllers[local_id]
	ui.hud.prompt = ""
	var best := 2.6
	var touch := InputBindings.is_touch_device()
	for id in session.items:
		var item: Dictionary = session.items[id]
		var distance := actor.global_position.distance_to(item["position"])
		if distance < best:
			best = distance
			ui.hud.prompt = "%s · %s ×%d" % ["PEGAR" if touch else "E / PEGAR", session.catalog[item["item_id"]]["name"], int(item["count"])]
	if is_instance_valid(ui.touch): ui.touch.interact_available = best < 2.6
	if world.near_fire(actor.global_position): ui.hud.prompt += "\nFogueira: inventário permite preparar carne"


func _on_player_command(player_id: String, action: String, payload: Dictionary) -> void:
	if player_id != local_id: return
	if action == "flashlight_toggled":
		if controllers.has(player_id):
			audio.play_at("flashlight", controllers[player_id].global_position, -6.0, 12.0)
		if network.role == "client":
			network.send_event("flashlight", {"enabled": bool(payload.get("enabled", false))})
		return
	if action == "weapon_switched":
		if controllers.has(player_id):
			audio.play_at("pickup_weapon", controllers[player_id].global_position, -6.0, 12.0)
		if network.role == "client":
			network.send_event("weapon_switch", {"weapon": str(payload.get("weapon", controllers[player_id].equipped if controllers.has(player_id) else "knife"))})
		return
	if network.role == "client":
		if action == "attack" and controllers.has(player_id):
			var actor: SurvivorController = controllers[player_id]
			var weapon_id := str(payload.get("weapon", actor.equipped))
			var is_firearm: bool = session != null and session.weapons.get(weapon_id, {}).get("kind") == "firearm"
			var flying_kick: bool = bool(payload.get("flying_kick", false)) and not is_firearm
			actor.trigger_fps_action("flying_kick" if flying_kick else ("shoot" if is_firearm else "attack"))
		network.send_event(action, payload)
	else:
		_execute_command(player_id, action, payload)


func _on_network_event(event: String, data: Dictionary) -> void:
	if network.role == "host":
		var player_id := network.player_for_peer(multiplayer.get_remote_sender_id())
		if player_id != "": _execute_command(player_id, event, data)
	else:
		_present_event(event, data)


func _execute_command(player_id: String, action: String, payload: Dictionary) -> void:
	if not controllers.has(player_id) or session.ended: return
	var actor: SurvivorController = controllers[player_id]
	match action:
		"attack": _perform_attack(actor, payload)
		"reload":
			var reload_weapon := str(payload.get("weapon", actor.equipped))
			if session.begin_reload(player_id, reload_weapon):
				actor.visual.action("reload")
				actor.trigger_fps_action("reload")
				audio.play_at("reload_shotgun" if reload_weapon == "shotgun" else "reload", actor.global_position, -3.0, 25.0)
				_present_reliable_event("reload", {"player_id": player_id, "weapon": reload_weapon})
		"interact": _interact(actor)
		"heal": _heal(actor)
		"consume":
			var item := str(payload.get("item", ""))
			if session.consume_item(player_id, item):
				actor.visual.action("heal")
				_item_feedback(actor, item)
		"cook":
			if session.cook(player_id, world.near_fire(actor.global_position)):
				audio.play_at("cook", actor.global_position, 0.0, 25.0)
				Vfx.sparkle(self, actor.global_position, Color("ffb25a"), 14)
		"drop":
			var item := str(payload.get("item", ""))
			var count := clampi(int(payload.get("count", 1)), 1, 99)
			var pos := actor.global_position - actor.visual.global_basis.z * 1.2
			pos.y = world.surface_height_at(pos.x, pos.z)
			var id := session.drop_item(player_id, item, count, pos)
			if id != "":
				_create_pickup(id)
				audio.play_at("drop", pos, -2.0, 20.0)
		"weapon_switch":
			var requested_weapon := str(payload.get("weapon", ""))
			if session.weapons.has(requested_weapon) and session.players[player_id].inventory.count_item(requested_weapon) > 0:
				actor.equip(requested_weapon)
		"flashlight":
			actor.set_flashlight(bool(payload.get("enabled", false)))
		"ping":
			audio.play_at("ping", actor.global_position, -4.0, 90.0)
			ui.hud.notify("%s marcou uma posição." % session.players[player_id].display_name)


func _perform_attack(actor: SurvivorController, payload: Dictionary) -> void:
	var weapon_id := str(payload.get("weapon", actor.equipped))
	var weapon := session.attack(actor.player_id, weapon_id)
	if weapon.is_empty():
		var info: Dictionary = session.weapons.get(weapon_id, {})
		if info.get("kind") == "firearm" and int(session.players[actor.player_id].inventory.magazines.get(weapon_id, 0)) <= 0:
			audio.play_at("dry_fire", actor.global_position, -2.0, 15.0)
		return
	var flying_kick: bool = bool(payload.get("flying_kick", false)) and str(weapon["kind"]) == "melee"
	var action_name := "flying_kick" if flying_kick else ("shoot" if weapon["kind"] == "firearm" else "attack")
	actor.visual.action(action_name)
	actor.trigger_fps_action(action_name)
	var eye := 0.85 if flying_kick else (0.32 if actor.prone else (0.85 if actor.crouched else 1.4))
	var direction := -actor.visual.global_basis.z
	var requested: Variant = payload.get("direction", direction)
	if requested is Vector3 and is_finite(requested.x) and is_finite(requested.y) and is_finite(requested.z) and requested.length_squared() > 0.1:
		direction = requested.normalized()
	var reach := float(weapon.get("range", 2.0)) + (0.45 if flying_kick else 0.0)
	actor.visual.rotation.y = atan2(-direction.x, -direction.z)
	actor.visual.force_update_transform()
	var solved := actor.shot_from_aim(payload.get("origin"), direction, reach)
	direction = solved["direction"]
	var any_hit := false
	var last_end := actor.global_position + Vector3.UP * eye + direction * reach
	var last_normal := Vector3.UP
	if weapon["kind"] == "firearm":
		var pellets := int(weapon.get("pellets", 1))
		var ray_origin: Vector3 = solved["origin"]
		var muzzle: Vector3 = solved.get("muzzle", ray_origin)
		var max_range := float(weapon["range"])
		for i in pellets:
			var shot := direction
			if pellets > 1:
				var right := direction.cross(Vector3.UP).normalized()
				var up := right.cross(direction).normalized()
				shot = (direction + right * _combat_rng.randf_range(-0.055, 0.055) + up * _combat_rng.randf_range(-0.055, 0.055)).normalized()
			var mask := 1 | 4 | 8
			if session.rules.get("friendly_fire", false): mask |= 2
			var end := ray_origin + shot * max_range
			var query := PhysicsRayQueryParameters3D.create(ray_origin, end, mask)
			query.exclude = [actor.get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(query)
			var landed := false
			var hit_pos := end
			var hit_normal := Vector3.UP
			if not hit.is_empty():
				hit_pos = hit["position"]
				hit_normal = hit.get("normal", Vector3.UP)
				landed = _damage_hit(hit.get("collider"), actor, float(weapon["damage"]), false)
			if not landed:
				# Authoritative forgiveness sweep along the verified aim ray (and shot ray):
				# compensates for Wi-Fi motion latency while strictly respecting walls and range.
				var max_dist := ray_origin.distance_to(hit_pos)
				var aim_from: Vector3 = solved.get("aim_origin", ray_origin)
				var aim_dir: Vector3 = solved.get("aim_direction", shot)
				var forgiving := _forgiving_firearm_target(aim_from, aim_dir, minf(max_range, max_dist + 1.5), actor)
				if forgiving.is_empty():
					forgiving = _forgiving_firearm_target(ray_origin, shot, max_dist, actor)
				if not forgiving.is_empty():
					hit_pos = forgiving["position"]
					hit_normal = -shot
					landed = _damage_hit(forgiving["collider"], actor, float(weapon["damage"]), false)
			any_hit = landed or any_hit
			end = hit_pos
			last_end = end
			last_normal = hit_normal
			if (not hit.is_empty() or landed) and i < 3:
				Vfx.impact(self, end, hit_normal, landed, settings.values["reduced_blood"])
			if landed and i == 0: audio.play_at("hit", end, -4.0, 30.0)
			Vfx.projectile(self, muzzle, end)
		spawns.alert(actor.global_position, float(weapon["noise"]))
		audio.play_at(str(weapon.get("sound", weapon_id)), actor.global_position, 0.0, 120.0, 0.04)
		Vfx.muzzle_flash(self, muzzle, direction)
	else:
		var shape := SphereShape3D.new()
		shape.radius = 1.05 if flying_kick else 0.9
		var origin := actor.global_position + Vector3.UP * eye
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, origin + direction * reach * (0.8 if flying_kick else 0.65))
		query.collision_mask = 4 | 8 | (2 if session.rules.get("friendly_fire", false) else 0)
		query.exclude = [actor.get_rid()]
		var hits := get_world_3d().direct_space_state.intersect_shape(query, 8)
		var swing := float(weapon["damage"]) * (1.2 if flying_kick else 1.0)
		for hit in hits:
			var landed := _damage_hit(hit.get("collider"), actor, swing, false)
			any_hit = landed or any_hit
			if landed:
				var body: Node3D = hit.get("collider")
				Vfx.impact(self, body.global_position + Vector3.UP * 1.1, -direction, true, settings.values["reduced_blood"])
		audio.play_at("melee", actor.global_position, -2.0, 25.0)
		if any_hit: audio.play_at("hit", actor.global_position + direction, -1.0, 30.0)
	if weapon["kind"] == "firearm" and any_hit: session.score.statistics[actor.player_id]["hits"] += 1
	_present_reliable_event("attack", {
		"player_id": actor.player_id,
		"weapon": weapon_id,
		"flying_kick": flying_kick,
		"direction": [snappedf(direction.x, 0.001), snappedf(direction.y, 0.001), snappedf(direction.z, 0.001)],
		"end": [snappedf(last_end.x, 0.01), snappedf(last_end.y, 0.01), snappedf(last_end.z, 0.01)],
		"hit": any_hit,
	})


## Authoritative host check for near-miss firearm rays caused by Wi-Fi movement latency.
## Measures distance to the actor's full vertical body segment (legs to head), never pierces walls,
## and checks clear line-of-sight against static world geometry (layer 1).
func _forgiving_firearm_target(origin: Vector3, direction: Vector3, max_dist: float, shooter: SurvivorController) -> Dictionary:
	if spawns == null or max_dist <= 0.2:
		return {}
	var space := get_world_3d().direct_space_state
	var best: Dictionary = {}
	var best_score := INF
	var candidates: Array = spawns.enemies.values() + spawns.animals.values()
	for node in candidates:
		if not is_instance_valid(node): continue
		if node is EnemyActor and node.state == "dead": continue
		if node is AnimalActor and node.state == "dead": continue
		var base_y: float = node.global_position.y
		var top_y: float = base_y + (2.15 if node is EnemyActor else (0.55 if node.species == "rabbit" else 1.25))
		var mid := Vector3(node.global_position.x, (base_y + top_y) * 0.5, node.global_position.z)
		var to_mid := mid - origin
		var along := to_mid.dot(direction)
		if along < 0.15 or along > max_dist + 0.5:
			continue
		var closest := origin + direction * along
		var clamped := Vector3(node.global_position.x, clampf(closest.y, base_y + 0.15, top_y), node.global_position.z)
		var radial := closest.distance_to(clamped)
		var tolerance := (0.62 if node is EnemyActor else 0.52)
		if radial > tolerance:
			continue
		if space != null:
			var los := PhysicsRayQueryParameters3D.create(origin, clamped, 1)
			los.exclude = [shooter.get_rid()]
			if not space.intersect_ray(los).is_empty():
				continue
		var score := along + radial * 4.0
		if score < best_score:
			best_score = score
			best = {"collider": node, "position": closest}
	return best


func _damage_hit(target: Variant, actor: SurvivorController, damage: float, environmental: bool) -> bool:
	if target is EnemyActor:
		target.receive_damage(damage, actor.player_id, environmental)
		return true
	if target is AnimalActor:
		target.kill(true)
		return true
	if target is SurvivorController and target != actor and session.rules.get("friendly_fire", false):
		session.apply_damage(target.player_id, damage, "Fogo amigo")
		return true
	return false


func _present_reliable_event(event: String, data: Dictionary) -> void:
	if network.role == "host": network.send_event(event, data)


func _present_event(event: String, data: Dictionary) -> void:
	if event == "hazard":
		var hp: Variant = data.get("position", [])
		if hp is Array and hp.size() == 3:
			_spawn_hazard_visual(Vector3(float(hp[0]), float(hp[1]), float(hp[2])), float(data.get("radius", 3.2)), float(data.get("remaining", 3.8)))
		return
	var id := str(data.get("player_id", ""))
	if not controllers.has(id): return
	var actor: SurvivorController = controllers[id]
	if event == "attack":
		var weapon := str(data.get("weapon", "knife"))
		var firearm: bool = session.weapons.get(weapon, {}).get("kind") == "firearm"
		actor.visual.action("flying_kick" if bool(data.get("flying_kick", false)) else ("shoot" if firearm else "attack"))
		audio.play_at(str(session.weapons.get(weapon, {}).get("sound", weapon)) if firearm else "melee", actor.global_position, 0.0, 120.0 if firearm else 25.0, 0.04)
		var did_hit := bool(data.get("hit", false))
		if firearm:
			var shot := -actor.visual.global_basis.z
			var serialized: Variant = data.get("direction", [])
			if serialized is Array and serialized.size() == 3:
				var candidate := Vector3(float(serialized[0]), float(serialized[1]), float(serialized[2]))
				if candidate.is_finite() and candidate.length_squared() > 0.1: shot = candidate.normalized()
			var muzzle := actor.muzzle_position()
			var end := muzzle + shot * float(session.weapons.get(weapon, {}).get("range", 45.0))
			var serialized_end: Variant = data.get("end", [])
			if serialized_end is Array and serialized_end.size() == 3:
				var candidate_end := Vector3(float(serialized_end[0]), float(serialized_end[1]), float(serialized_end[2]))
				if candidate_end.is_finite(): end = candidate_end
			Vfx.muzzle_flash(self, muzzle, shot)
			Vfx.projectile(self, muzzle, end)
			if did_hit:
				Vfx.impact(self, end, -shot, true, settings.values["reduced_blood"])
				audio.play_at("hit", end, -4.0, 30.0)
		elif did_hit:
			audio.play_at("hit", actor.global_position, -1.0, 30.0)
	elif event == "weapon_switch":
		var w := str(data.get("weapon", ""))
		if w != "" and actor.equipped != w:
			actor.equip(w)
	elif event == "reload":
		actor.visual.action("reload")
		actor.trigger_fps_action("reload")
		audio.play_at("reload_shotgun" if str(data.get("weapon", "")) == "shotgun" else "reload", actor.global_position, -3.0, 25.0)


func _interact(actor: SurvivorController) -> void:
	var best := 2.6
	var selected := ""
	for id in session.items:
		var distance := actor.global_position.distance_to(session.items[id]["position"])
		if distance < best:
			best = distance
			selected = id
	var item_type := ""
	if selected != "": item_type = str(session.items[selected]["item_id"])
	if selected != "" and session.collect_item(selected, actor.player_id):
		if pickups.has(selected): pickups[selected].queue_free()
		pickups.erase(selected)
		actor.visual.action("interact")
		if session.weapons.has(item_type):
			actor.equip(item_type)
			_present_reliable_event("weapon_switch", {"player_id": actor.player_id, "weapon": item_type})
		var sound := "pickup"
		if session.weapons.has(item_type): sound = "pickup_weapon"
		elif item_type.begins_with("ammo"): sound = "pickup_ammo"
		audio.play_at(sound, actor.global_position, -2.0, 20.0)
		Vfx.sparkle(self, actor.global_position, Color("ffd479"), 14)


func _heal(actor: SurvivorController) -> void:
	var state: PlayerState = session.players[actor.player_id]
	var choices := ["medkit", "bandage", "cooked_meat", "canned_food", "fruit", "water"]
	if state.hp > 65: choices = ["cooked_meat", "canned_food", "fruit", "water", "bandage", "medkit"]
	for item in choices:
		if state.inventory.count_item(item) > 0 and session.consume_item(actor.player_id, item):
			actor.visual.action("heal")
			_item_feedback(actor, item)
			return
	ui.hud.notify("Nenhum alimento ou medicamento disponível.")


func _inventory_command(action: String, item_id: String, count: int) -> void:
	var payload := {"item": item_id, "count": count}
	if network.role == "client": network.send_event(action, payload)
	else: _execute_command(local_id, action, payload)
	ui.close_inventory()
	ui.toggle_inventory()


func _create_session_item(item: String, count: int, pos: Vector3) -> void:
	var grounded := pos
	if world != null:
		var floor_y := world.surface_height_at(pos.x, pos.z)
		if world.is_sheltered(Vector3(pos.x, floor_y + 0.5, pos.z)):
			grounded.y = floor_y + 0.03
		else:
			grounded.y = floor_y
	var id := session.spawn_item(item, count, grounded)
	if id != "": _create_pickup(id)


func _create_pickup(id: String) -> void:
	if pickups.has(id) or not session.items.has(id): return
	var data: Dictionary = session.items[id]
	var pickup := WorldPickup.new()
	var pos: Vector3 = data["position"]
	var normal := Vector3.UP
	if world != null:
		var floor_y := world.surface_height_at(pos.x, pos.z)
		pos.y = floor_y + (0.03 if world.is_sheltered(Vector3(pos.x, floor_y + 0.5, pos.z)) else 0.0)
		normal = world.surface_normal_at(pos.x, pos.z)
	pickup.position = pos
	add_child(pickup)
	pickup.setup(id, str(data["item_id"]), int(data["count"]), session.catalog[data["item_id"]]["name"], normal)
	pickups[id] = pickup


func _create_hazard(pos: Vector3, radius: float, remaining: float) -> void:
	_spawn_hazard_visual(pos, radius, remaining)
	_present_reliable_event("hazard", {"position": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)], "radius": radius, "remaining": remaining})


func _spawn_hazard_visual(pos: Vector3, _radius: float, remaining: float) -> void:
	var visual: Node3D = load("res://scripts/world/hazard_visual.gd").new()
	var ground_y := world.surface_height_at(pos.x, pos.z) if world != null else pos.y
	visual.position = Vector3(pos.x, ground_y + 0.06, pos.z)
	visual.ground_normal = world.surface_normal_at(pos.x, pos.z) if world != null else Vector3.UP
	visual.remaining = remaining
	add_child(visual)


func _item_feedback(actor: SurvivorController, item_id: String) -> void:
	audio.play_at(ITEM_SOUNDS.get(item_id, "eat"), actor.global_position, -1.0, 18.0)
	if item_id in ["medkit", "bandage"]:
		audio.play_at("heal", actor.global_position, -7.0, 18.0)
		Vfx.sparkle(self, actor.global_position, Color("7dff9a"), 28)
	else:
		Vfx.sparkle(self, actor.global_position, Color("ffe08a"), 12)


func _end_match_audio() -> void:
	audio.leave_world()
	audio.set_low_health(0.0)
	audio.play_ui("sting_gameover", -3.0)
	audio.play_music("results", 3.0)


static func _family(enemy_type: String) -> String:
	for family in ["zombie", "vampire", "witch", "werewolf"]:
		if enemy_type.begins_with(family): return family
	return "zombie"


## Monster voices (idle growls, alert screams, pain, death) and the danger level for music.
func _update_creature_audio(listener: Vector3, delta: float) -> float:
	if spawns == null: return 0.0
	var danger := 0.0
	var seen: Dictionary = {}
	for id in spawns.enemies:
		var enemy_ref: Variant = spawns.enemies[id]
		if not is_instance_valid(enemy_ref): continue
		var enemy: EnemyActor = enemy_ref
		seen[id] = true
		var family := _family(enemy.enemy_type)
		var info: Dictionary = _enemy_audio.get(id, {"state": enemy.state, "hp": enemy.hp, "next": randf_range(2.0, 9.0)})
		var pos := enemy.global_position + Vector3.UP * 1.2
		var distance := listener.distance_to(enemy.global_position)
		var hunting: bool = enemy.state in ["chase", "telegraph"]
		if enemy.state == "dead":
			if info["state"] != "dead":
				audio.play_at(family + "_death", pos, 2.0, 55.0)
				Vfx.monster_death(self, enemy.global_position, MONSTER_TINT.get(family, Color.WHITE))
		else:
			if enemy.hp < float(info["hp"]) - 0.01:
				audio.play_at("enemy_hurt" if family != "werewolf" else "werewolf_growl", pos, -2.0, 40.0, 0.12)
			if hunting and info["state"] in ["idle", "patrol", "investigate"]:
				var alert: String = {"zombie": "zombie_alert", "vampire": "vampire_screech", "witch": "witch_cackle", "werewolf": "werewolf_howl"}[family]
				audio.play_at(alert, pos, 1.0, 70.0, 0.08)
				info["next"] = randf_range(3.0, 6.0)
			if enemy.state == "telegraph" and info["state"] != "telegraph" and family == "witch":
				audio.play_at("spell", pos, 0.0, 45.0)
			info["next"] = float(info["next"]) - delta
			if float(info["next"]) <= 0.0:
				info["next"] = randf_range(2.5, 5.0) if hunting else randf_range(6.0, 13.0)
				if distance < 45.0:
					var growl: String = {"zombie": "zombie_growl", "vampire": "vampire_hiss", "witch": "witch_cackle", "werewolf": "werewolf_growl"}[family]
					audio.play_at(growl, pos, -3.0 if hunting else -7.0, 45.0, 0.1)
			if hunting and distance < 30.0:
				danger = maxf(danger, 1.0 - distance / 34.0)
		info["state"] = enemy.state
		info["hp"] = enemy.hp
		_enemy_audio[id] = info
	for id in _enemy_audio.keys():
		if not seen.has(id): _enemy_audio.erase(id)
	for id in spawns.animals:
		var animal_ref: Variant = spawns.animals[id]
		if not is_instance_valid(animal_ref): continue
		var animal: AnimalActor = animal_ref
		if animal.state == "dead" and _animal_states.get(id, "") != "dead":
			audio.play_at("animal_death", animal.global_position + Vector3.UP * 0.5, -2.0, 35.0)
			Vfx.impact(self, animal.global_position + Vector3.UP * 0.5, Vector3.UP, true, settings.values["reduced_blood"])
		_animal_states[id] = animal.state
	return danger


func _update_footsteps(delta: float) -> void:
	if world == null or delta <= 0.0: return
	for id in controllers:
		var actor: SurvivorController = controllers[id]
		if not session.players.has(id) or session.players[id].state != "alive":
			_step_last.erase(id)
			continue
		var pos := actor.global_position
		var last: Vector3 = _step_last.get(id, pos)
		_step_last[id] = pos
		var moved := Vector2(pos.x - last.x, pos.z - last.z).length()
		if moved > 2.5: continue
		var speed := moved / delta
		var travelled: float = float(_step_distance.get(id, 0.0)) + moved
		var stride := 0.95 if speed > 4.6 else (0.38 if actor.prone else (0.55 if actor.crouched else 0.72))
		if travelled >= stride:
			travelled = 0.0
			var surface := "grass"
			if world.is_road(pos): surface = "road"
			elif environment and environment.snow_cover() > 0.4: surface = "snow"
			var step_db := -16.0 if actor.prone else (-13.0 if actor.crouched else (-4.0 if speed > 4.6 else -7.0))
			audio.play_at("step_" + surface, pos, step_db, 22.0, 0.12)
		_step_distance[id] = travelled


func _update_player_feedback() -> void:
	for id in session.players:
		var state: PlayerState = session.players[id]
		var previous: float = float(_player_hp.get(id, state.hp))
		_player_hp[id] = state.hp
		if state.hp < previous - 0.5 and state.state == "alive" and controllers.has(id):
			var actor: SurvivorController = controllers[id]
			audio.play_at("player_hurt_" + ("female" if actor.character == "female" else "male"), actor.global_position + Vector3.UP * 1.5, 0.0, 30.0, 0.08)
			Vfx.impact(self, actor.global_position + Vector3.UP * 1.2, Vector3.UP, true, settings.values["reduced_blood"])
			if id == local_id and settings.values["haptics"]: Input.vibrate_handheld(70)
		if id == local_id:
			audio.set_low_health(clampf((35.0 - state.hp) / 30.0, 0.0, 1.0) if state.state == "alive" else 0.0)


func _update_vehicle_audio() -> void:
	if traffic == null: return
	var listener: Vector3 = controllers[local_id].global_position if controllers.has(local_id) else Vector3.ZERO
	for car in traffic.vehicles.values():
		if not is_instance_valid(car): continue
		var distance := listener.distance_to(car.global_position)
		if distance < 18.0 and not car.has_meta("passed"):
			car.set_meta("passed", true)
			audio.play_at("car_pass", car.global_position, 2.0, 70.0, 0.05)
		if distance < 11.0 and not car.has_meta("honked"):
			car.set_meta("honked", true)
			audio.play_at("car_horn", car.global_position, 0.0, 80.0)


func _on_player_died(player_id: String, cause: String) -> void:
	var actor: SurvivorController = controllers[player_id]
	for id in session.items:
		if session.items[id]["position"] == Vector3.ZERO:
			session.items[id]["position"] = actor.global_position
			_create_pickup(id)
	actor.aiming = false
	actor._sync_aim_view(1.0)
	actor.visual.action("death")
	audio.play_at("player_death_" + ("female" if actor.character == "female" else "male"), actor.global_position, 0.0, 50.0)
	if player_id == local_id:
		audio.play_ui("sting_life_lost", -4.0)
		audio.set_low_health(0.0)
		ui.hud.notify("Você caiu: %s" % cause)
		if session.players[player_id].state == "eliminated": _enable_spectator()


func _on_respawn(player_id: String) -> void:
	if not controllers.has(player_id): return
	var actor: SurvivorController = controllers[player_id]
	var near := actor.global_position
	for id in controllers:
		if id != player_id and session.players[id].state == "alive": near = controllers[id].global_position
	actor.global_position = world.safe_position(near, 8.0, 18.0) + Vector3.UP * 0.12
	actor.prone = false
	actor.crouched = false
	actor._crouch_hold = 0.0
	actor._apply_capsule()
	actor.visual.visible = true
	actor.visual.revive()
	actor.visual.set_stance(false, false, 1.0)
	audio.play_at("respawn", actor.global_position, -2.0, 30.0)
	Vfx.sparkle(self, actor.global_position, Color("9fd8ff"), 30)
	if player_id == local_id and actor.camera:
		actor.camera.current = true
		ui.hud.notify("Você retornou. Proteção por 3 s; atacar a cancela.")


func _enable_spectator() -> void:
	if _spectator: return
	_spectator = Camera3D.new()
	add_child(_spectator)
	_spectator.current = true


func _update_spectator(delta: float) -> void:
	if not _spectator or not session.players.has(local_id): return
	if session.players[local_id].state != "eliminated": return
	for id in controllers:
		if id != local_id and session.players[id].state != "eliminated":
			var target: Vector3 = controllers[id].global_position
			_spectator.position = _spectator.position.lerp(target + Vector3(4, 3, 4), 1.0 - exp(-5.0 * delta))
			_spectator.look_at(target + Vector3.UP)
			return


func _on_finished(summary: Dictionary) -> void:
	_end_match_audio()
	history.append_result(summary)
	if network.role == "host": network.publish_result(summary)
	DisplayServer.screen_set_keep_on(false)
	ui.show_results(summary, history.best(str(summary.get("mode", "")), str(summary.get("difficulty", ""))))
	print("MATCH_FINISHED ", summary.get("match_id"), " score=", summary.get("team_score"), " status=", summary.get("status"))


func _on_network_result(summary: Dictionary) -> void:
	_end_match_audio()
	if session and not session.ended:
		session.ended = true
		session.summary = summary.duplicate(true)
	history.append_result(summary)
	ui.show_results(summary, history.best(str(summary.get("mode", "")), str(summary.get("difficulty", ""))))


func _sync_reliable_state(force := false) -> void:
	if session == null or network.role != "host": return
	var payload: Dictionary = {}
	var inventories: Dictionary = {}
	for id in controllers:
		if not session.players.has(id): continue
		var inv: Dictionary = session.players[id].inventory.serialize()
		var inv_sig := JSON.stringify(inv).sha256_text()
		if force or _last_inventory_signatures.get(id, "") != inv_sig:
			_last_inventory_signatures[id] = inv_sig
			inventories[id] = inv
	if not inventories.is_empty():
		payload["inventories"] = inventories
	var item_data: Array = []
	for id in session.items:
		var item: Dictionary = session.items[id].duplicate(true)
		var p: Vector3 = item["position"]
		item["position"] = [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
		item["instance_id"] = id
		item_data.append(item)
	var items_sig := JSON.stringify(item_data).sha256_text()
	if force or items_sig != _last_items_signature:
		_last_items_signature = items_sig
		payload["items"] = item_data
	if not payload.is_empty():
		network.broadcast_state(payload)


func _apply_reliable_state(state: Dictionary) -> void:
	if session == null or network.role != "client": return
	_host_lost_msec = 0
	var inventories: Dictionary = state.get("inventories", {})
	for id in inventories:
		if session.players.has(id):
			session.players[id].inventory.restore(inventories[id], session.catalog)
	if state.has("items"):
		_sync_items(state.get("items", []))


func _make_snapshot() -> Dictionary:
	var players_data: Array = []
	for id in controllers:
		var controller: SurvivorController = controllers[id]
		var serialized_state: Dictionary = session.players[id].serialize()
		serialized_state.erase("inventory")
		players_data.append({
			"id": id,
			"state": serialized_state,
			"position": [snappedf(controller.global_position.x, 0.005), snappedf(controller.global_position.y, 0.005), snappedf(controller.global_position.z, 0.005)],
			"yaw": snappedf(controller.visual.rotation.y, 0.01),
			"speed": snappedf(Vector2(controller.velocity.x, controller.velocity.z).length() / 5.5, 0.02),
			"aiming": controller.aiming,
			"equipped": controller.equipped,
			"posture": controller.posture_name(),
			"flashlight": controller.flashlight_enabled,
		})
	var actors := spawns.snapshots()
	return {"players": players_data, "clock": session.clock.snapshot(), "score": session.score.serialize(), "enemies": actors["enemies"], "animals": actors["animals"], "vehicles": traffic.snapshots()}


func _apply_snapshot(snapshot: Dictionary) -> void:
	if session == null or network.role != "client": return
	_host_lost_msec = 0
	session.clock.restore(snapshot.get("clock", {}))
	var score_data: Dictionary = snapshot.get("score", {})
	session.score.monster_points = int(score_data.get("monster_points", 0))
	session.score.active_seconds = float(score_data.get("active_seconds", 0))
	session.score.statistics = score_data.get("statistics", {}).duplicate(true)
	for data in snapshot.get("players", []):
		var id := str(data.get("id", ""))
		if not controllers.has(id) or not session.players.has(id): continue
		_restore_player(session.players[id], data.get("state", {}))
		var equipped_id := str(data.get("equipped", "knife"))
		var ctrl: SurvivorController = controllers[id]
		if not ctrl.is_local:
			if ctrl.equipped != equipped_id: ctrl.equip(equipped_id)
		elif session.players[id].inventory.count_item(ctrl.equipped) <= 0 and ctrl.equipped != equipped_id:
			ctrl.equip(equipped_id)
		ctrl.apply_snapshot(data)
	_sync_enemies(snapshot.get("enemies", []))
	_sync_animals(snapshot.get("animals", []))
	_sync_vehicles(snapshot.get("vehicles", []))
	if snapshot.has("items"): _sync_items(snapshot.get("items", []))


func _restore_player(player: PlayerState, data: Dictionary) -> void:
	for key in ["hp", "lives", "stamina", "hunger", "state", "respawn_left", "invulnerable_left", "connected", "abandoned", "deaths", "damage_received", "supplies_used", "last_death_cause"]:
		if data.has(key): player.set(key, data[key])
	if data.has("inventory"): player.inventory.restore(data["inventory"], session.catalog)


func _sync_enemies(list: Array) -> void:
	var present: Dictionary = {}
	for data in list:
		var id := str(data.get("id", ""))
		if id == "": continue
		present[id] = true
		if not spawns.enemies.has(id):
			var p: Array = data.get("position", [0, 0, 0])
			var enemy := spawns.spawn_enemy_at(str(data.get("type", "zombie")), Vector3(p[0], p[1], p[2]), id)
			enemy.is_authority = false
		spawns.enemies[id].apply_snapshot(data)
	for id in spawns.enemies.keys():
		if not present.has(id):
			spawns.enemies[id].queue_free()
			spawns.enemies.erase(id)


func _sync_animals(list: Array) -> void:
	var present: Dictionary = {}
	for data in list:
		var id := str(data.get("id", ""))
		present[id] = true
		if not spawns.animals.has(id):
			var animal := AnimalActor.new()
			spawns.add_child(animal)
			animal.setup(id, str(data.get("species", "deer")), _last_seed, world)
			animal.is_authority = false
			spawns.animals[id] = animal
		spawns.animals[id].apply_snapshot(data)
	for id in spawns.animals.keys():
		if not present.has(id):
			spawns.animals[id].queue_free()
			spawns.animals.erase(id)


func _sync_vehicles(list: Array) -> void:
	var present: Dictionary = {}
	for data in list:
		var id := str(data.get("id", ""))
		present[id] = true
		if not traffic.vehicles.has(id):
			var car := VehicleActor.new()
			traffic.add_child(car)
			car.setup(id, int(data.get("direction", 1)), int(data.get("variant", 0)), _last_seed, int(data.get("paint", 0)))
			car.is_authority = false
			traffic.vehicles[id] = car
		traffic.vehicles[id].apply_snapshot(data)
	for id in traffic.vehicles.keys():
		if not present.has(id):
			traffic.vehicles[id].queue_free()
			traffic.vehicles.erase(id)


func _sync_items(list: Array) -> void:
	var present: Dictionary = {}
	for data in list:
		var id := str(data.get("instance_id", ""))
		present[id] = true
		var p: Array = data.get("position", [0, 0, 0])
		session.items[id] = {"item_id": data.get("item_id", ""), "count": int(data.get("count", 0)), "position": Vector3(p[0], p[1], p[2])}
		if not pickups.has(id): _create_pickup(id)
	for id in session.items.keys():
		if not present.has(id):
			session.items.erase(id)
			if pickups.has(id): pickups[id].queue_free()
			pickups.erase(id)


func _on_network_input(peer_id: int, packet: Dictionary) -> void:
	var id := network.player_for_peer(peer_id)
	if controllers.has(id): controllers[id].set_remote_input(packet)


func _on_peer_lost(player_id: String) -> void:
	if session and session.players.has(player_id):
		session.players[player_id].connected = false
		_disconnected[player_id] = session.clock.elapsed
		if is_instance_valid(ui.hud): ui.hud.notify("Parceiro desconectado; estado preservado por 45 s.")


func _on_peer_reconnected(_peer_id: int, player_id: String) -> void:
	if session and session.players.has(player_id):
		session.players[player_id].connected = true
		_disconnected.erase(player_id)
		_last_items_signature = ""
		_last_inventory_signatures.clear()
		_sync_reliable_state(true)
		network.broadcast_snapshot(_make_snapshot())


func _check_disconnected() -> void:
	for id in _disconnected:
		if session.clock.elapsed - float(_disconnected[id]) >= MatchRules.RECONNECT_GRACE_SECONDS:
			session.players[id].abandoned = true
	if session.players.values().all(func(player: PlayerState): return player.abandoned or not player.connected):
		session.finish("Todos os participantes saíram", false)


func _restart() -> void:
	if network.role == "client": return
	if network.role == "host":
		network.match_active = false
		if not network.start_match(_new_seed(), _last_rules): _return_to_menu()
	else:
		_start_match(_new_seed(), _last_rules, _participants)


func _return_to_menu() -> void:
	get_tree().paused = false
	if session and session.started and not session.ended: session.finish("Partida abandonada", false)
	network.close()
	_clear_match()
	audio.leave_world()
	DisplayServer.screen_set_keep_on(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.show_menu()


func _clear_match() -> void:
	if _spectator:
		_spectator.queue_free()
		_spectator = null
	for child in get_children():
		if child is ForestWorld or child is EnvironmentDirector or child is SpawnDirector or child is TrafficDirector or child is SurvivorController or child is WorldPickup:
			child.queue_free()
	controllers.clear()
	pickups.clear()
	world = null
	environment = null
	spawns = null
	traffic = null
	_disconnected.clear()


func _change_setting(key: String, value: Variant) -> void:
	settings.set_value(key, value)
	settings.values = settings.values
	ui.settings = settings.values
	settings.apply()
	InputBindings.configure(settings.values.get("key_bindings", {}), InputBindings.is_touch_device())
	if environment:
		environment.apply_settings(settings.values)
	if world:
		world.apply_settings(settings.values)
	if is_instance_valid(ui.touch):
		ui.touch.opacity = settings.values["touch_opacity"]
		ui.touch.control_scale = settings.values["touch_size"]
		ui.touch.left_handed = settings.values["left_handed"]
		ui.touch.custom_layout = settings.values["touch_layout"].duplicate(true)
		ui.touch.queue_redraw()
	if is_instance_valid(ui.touch):
		ui.touch.haptics = settings.values["haptics"]
	for controller in controllers.values():
		controller.sensitivity = settings.values["mouse_sensitivity"]
		controller.fov = settings.values["fov"]
		controller.touch_sensitivity = settings.values["touch_look"]
		controller.aim_assist = settings.values["aim_assist"]
		controller.volumetric_beam_enabled = bool(settings.values.get("volumetric_beam_enabled", true))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit_clean.call_deferred()
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_instance_valid(ui) and is_instance_valid(ui.touch):
			ui.touch.release_all()
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT and session and session.started and network.role == "offline" and "--qa-play" not in OS.get_cmdline_user_args():
			get_tree().paused = true
			if is_instance_valid(ui): ui.show_pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and network.role == "client" and network.peer == null and network.has_meta("last_address"):
		network.join_game(network.get_meta("last_address"), settings.values["profile_name"], ui._character, network.reconnect_token)


func _exit_tree() -> void:
	Vfx.release_cache()
	VehicleActor.release_shared_materials()
	CharacterVisual.release_shared_materials()


## Technique 41 (Shader precompilation warmup): briefly submits core combat/weather/world shader
## materials on tiny offscreen/front quads for 1 frame so first gunfire/weather causes no hitch.
func _warmup_shaders() -> void:
	if not controllers.has(local_id) or controllers[local_id].camera == null:
		return
	var cam: Camera3D = controllers[local_id].camera
	var holder := Node3D.new()
	holder.name = "ShaderWarmup"
	holder.position = Vector3(0.0, 0.0, -1.5)
	cam.add_child(holder)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.002, 0.002)
	var mats: Array[Material] = []
	if world:
		if world.ground_shader_material: mats.append(world.ground_shader_material)
		if world.water_material: mats.append(world.water_material)
		if world.tree_shader_material: mats.append(world.tree_shader_material)
		if world.impostor_material: mats.append(world.impostor_material)
		if world.grass_material: mats.append(world.grass_material)
	if controllers[local_id].flashlight_beam_mat:
		mats.append(controllers[local_id].flashlight_beam_mat)
	for i in mats.size():
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mats[i]
		mi.position = Vector3((float(i) - 3.0) * 0.005, 0.0, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
	get_tree().create_timer(0.1).timeout.connect(func():
		if is_instance_valid(holder): holder.queue_free()
	)


## Technique 37 (Dynamic Resolution Scaling with hysteresis): scales 3D render target only while
## preserving native crisp HUD on CanvasLayer. Opt-in via settings["dynamic_resolution"].
func _update_dynamic_resolution(delta: float) -> void:
	if DisplayServer.get_name() == "headless" or settings == null:
		return
	if not bool(settings.values.get("dynamic_resolution", false)):
		return
	var frame_ms := clampf(delta * 1000.0, 2.0, 100.0)
	_dynres_avg_ms = lerpf(_dynres_avg_ms, frame_ms, 0.08)
	_dynres_cooldown -= delta
	if _dynres_cooldown > 0.0:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var target_ms := 33.33 if OS.has_feature("mobile") else 16.67
	var cur := vp.scaling_3d_scale
	if _dynres_avg_ms > target_ms * 1.15 and cur > 0.72:
		vp.scaling_3d_scale = maxf(0.72, snappedf(cur - 0.06, 0.01))
		_dynres_cooldown = 1.2
	elif _dynres_avg_ms < target_ms * 0.82 and cur < float(settings.values.get("render_scale", 1.0)):
		vp.scaling_3d_scale = minf(float(settings.values.get("render_scale", 1.0)), snappedf(cur + 0.04, 0.01))
		_dynres_cooldown = 1.5


func _quit_clean() -> void:
	if audio: audio.stop_all()
	# Let the audio mixer drop stopped playbacks before the engine shuts down.
	await get_tree().create_timer(0.25, true, false, true).timeout
	await get_tree().process_frame
	get_tree().quit()


func _read_qa_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): _capture_path = arg.trim_prefix("--capture=")
		if arg.begins_with("--capture-menu="):
			_capture_menu(arg.trim_prefix("--capture-menu="))
			return
	if "--qa-play" not in OS.get_cmdline_user_args() and _capture_path == "": return
	var rules := MatchRules.defaults()
	rules["ranked"] = false
	var qa_character := "female"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-hour="): rules["start_hour"] = float(arg.trim_prefix("--qa-hour="))
		if arg.begins_with("--qa-weather="): rules["season"] = "winter" if arg.contains("snow") else "summer"
		if arg.begins_with("--qa-character="): qa_character = arg.trim_prefix("--qa-character=")
	_start_match(7419, rules, [{"id": "host", "name": "QA", "character": qa_character, "connected": true}])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-weather="): session.clock.force_weather_for_qa(arg.trim_prefix("--qa-weather="))
	if "--qa-no-fog" in OS.get_cmdline_user_args(): environment.environment.fog_enabled = false
	if "--qa-traffic" in OS.get_cmdline_user_args(): _qa_traffic_lineup()
	var actor: SurvivorController = controllers[local_id]
	if "--qa-road" in OS.get_cmdline_user_args():
		actor.global_position = Vector3(2.75, ForestWorld.ROAD_SURFACE_Y + 0.2, 30.0)
		actor.yaw = 0.0
		actor.pitch = -0.12
	if "--qa-flashlight" in OS.get_cmdline_user_args(): actor.set_flashlight(true)
	if "--qa-crouch" in OS.get_cmdline_user_args():
		actor._set_posture("crouch")
	if "--qa-prone" in OS.get_cmdline_user_args():
		actor._set_posture("prone")
	if "--qa-aim" in OS.get_cmdline_user_args():
		var qa_weapon := "pistol"
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--qa-weapon="): qa_weapon = arg.trim_prefix("--qa-weapon=")
		session.give_item(local_id, qa_weapon, 1)
		actor.equip(qa_weapon)
		actor.aim_offset = Vector2.ZERO
		Input.action_press("aim")
	if "--qa-fps" in OS.get_cmdline_user_args():
		ui.hud.show_fps = true
		ui.hud.set_touch_mode(ui.touch.visible)
	if _capture_path != "": _capture.call_deferred()


## QA/documentation only: one parked vehicle of every type along the road next to the player.
func _qa_traffic_lineup() -> void:
	var player: SurvivorController = controllers[local_id]
	player.global_position = Vector3(10.5, world.surface_height_at(10.5, 30.0) + 0.05, 30.0)
	player.yaw = deg_to_rad(28.0)
	player.pitch = -0.18
	for i in VehicleActor.TYPES.size():
		var car := VehicleActor.new()
		traffic.add_child(car)
		var lane := -1 if i % 2 == 0 else 1
		car.setup("qa-lineup-%d" % i, lane, i, 31 + i * 7, i)
		car.is_authority = false
		car.position = Vector3(VehicleActor.lane_x(lane, i), VehicleActor.road_height(), 18.0 - i * 9.5)


func _capture_menu(path: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--qa-setup": ui.show_setup("solo")
		if arg == "--qa-settings": ui.show_settings("menu")
	for i in 150: await get_tree().process_frame
	if "--qa-graphics" in OS.get_cmdline_user_args():
		for scroll in ui.root.find_children("*", "ScrollContainer", true, false):
			scroll.scroll_vertical = 680
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	print("MENU_CAPTURE ", path, " result=", image.save_png(path), " size=", image.get_size())
	_quit_clean()


func _capture() -> void:
	for i in 50: await get_tree().process_frame
	var actor: SurvivorController = controllers[local_id]
	if "--qa-front" in OS.get_cmdline_user_args():
		actor.set_physics_process(false)
		actor.visual.rotation.y = actor.yaw + PI
		await get_tree().process_frame
	if "--qa-shot" in OS.get_cmdline_user_args():
		var point := actor.aim_screen_point()
		_perform_attack(actor, {"weapon": "pistol", "direction": actor.camera.project_ray_normal(point)})
		await get_tree().create_timer(0.025).timeout
	if "--clean" in OS.get_cmdline_user_args() and is_instance_valid(ui.root): ui.root.hide()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var result := image.save_png(_capture_path)
	print("GAME_CAPTURE ", _capture_path, " result=", result, " size=", image.get_size())
	if is_instance_valid(ui) and is_instance_valid(ui.root):
		print("UI_DEBUG root=", ui.root.size, " hud=", ui.hud.size if is_instance_valid(ui.hud) else Vector2.ZERO)
		if is_instance_valid(ui.hud):
			var score_label: Label = ui.hud.get("_score")
			print("UI_DEBUG score pos=", score_label.position, " global=", score_label.global_position, " anchors=", score_label.anchor_left, ",", score_label.anchor_right)
	_quit_clean()
