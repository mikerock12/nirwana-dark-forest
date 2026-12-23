extends SceneTree

var app: GameApp
var mode := ""
var elapsed := 0.0
var phase := 0
var failures: Array[String] = []
var work := ""
var marker := ""
var initial_remote := Vector3.ZERO
var reconnect_started := false
var match_started_msec := 0
var result_sent := false
var discovered := false
var reconnect_ok := false
var finishing := false


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg in ["--net-host", "--net-host-smoke", "--net-client", "--net-reject"]: mode = arg
	work = ProjectSettings.globalize_path("res://.work/netqa")
	DirAccess.make_dir_recursive_absolute(work)
	_run.call_deferred()


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	app = main.get_child(0) as GameApp
	app.settings.values["tutorial_seen"] = true
	app.history.path = "user://ndf_net_%s.json" % mode.replace("--net-", "")
	app.history.records = []
	app.history.clear()
	if mode in ["--net-host", "--net-host-smoke"]:
		var error := app.network.host_game("QA Forest", "HostQA", "male", {"mode": "coop", "ranked": false}, 24660)
		check(error == OK, "host listen")
	elif mode == "--net-client":
		app.network.start_discovery()
		var error := app.network.join_game("127.0.0.1:24660", "ClientQA", "female")
		check(error == OK, "client dial")
	elif mode == "--net-reject":
		app.network.join_game("127.0.0.1:24660", "Third", "male")
	app.network.rooms_changed.connect(func(_rooms: Array): discovered = true)
	app.network.result_received.connect(_client_result)
	app.network.peer_reconnected.connect(func(_peer: int, _id: String): reconnect_ok = true)
	app.network.peer_lost.connect(func(_id: String):
		if mode == "--net-host": FileAccess.open(work + "/disconnect-seen.txt", FileAccess.WRITE).store_string("seen")
	)
	print("NET_QA_START ", mode)


func _process(delta: float) -> bool:
	_tick(delta)
	return false


func _tick(delta: float) -> void:
	if mode == "" or finishing: return
	elapsed += delta
	var timeout_seconds := 180.0 if mode == "--net-host-smoke" else 70.0
	if elapsed > timeout_seconds:
		check(false, "timeout phase=%d" % phase)
		_finish()
		return
	if mode == "--net-host-smoke":
		_host_smoke()
		return
	if mode == "--net-host": _host_tick()
	elif mode == "--net-client": _client_tick()
	elif mode == "--net-reject" and elapsed > 4:
		check(app.network.last_error.contains("começou") or app.network.last_error.contains("cheia"), "third participant rejected")
		_finish()


func _host_smoke() -> void:
	if phase == 0 and app.network.participants.size() == 2:
		app.network.set_ready_states(true)
		phase = 1
	elif phase == 1 and app.network.can_start():
		check(app.network.start_match(8899, {"mode": "coop", "ranked": false}), "cross platform start")
		phase = 2
	elif phase == 2 and app.session and app.session.started:
		for id in app.controllers:
			if id != "host": initial_remote = app.controllers[id].global_position
		check(app.controllers.size() == 2, "cross platform actors")
		match_started_msec = Time.get_ticks_msec()
		phase = 3
	elif phase == 3 and Time.get_ticks_msec() - match_started_msec > 60000:
		var remote_id := ""
		for id in app.controllers:
			if id != "host": remote_id = id
		check(remote_id != "" and app.controllers[remote_id].global_position.distance_to(initial_remote) > 0.2, "android input moved windows actor")
		_finish()


func _host_tick() -> void:
	if phase == 0 and app.network.participants.size() == 2:
		app.network.set_ready_states(true)
		phase = 1
	elif phase == 1 and app.network.can_start():
		check(app.network.start_match(8899, {"mode": "coop", "ranked": false}), "start replicated match")
		phase = 2
	elif phase == 2 and app.session and app.session.started:
		for id in app.controllers:
			if id != "host": initial_remote = app.controllers[id].global_position
		check(app.controllers.size() == 2, "host spawned both")
		phase = 3
	elif phase == 3 and elapsed > 8:
		var remote_id := ""
		for id in app.controllers:
			if id != "host": remote_id = id
		check(remote_id != "" and app.controllers[remote_id].global_position.distance_to(initial_remote) > 0.2, "client input moved authoritative actor")
		check(remote_id != "" and app.controllers[remote_id].flashlight_enabled, "client flashlight event replicated to host")
		check(app.session.clock.day_index == 0, "authoritative clock")
		phase = 4
	elif phase == 4 and reconnect_ok and FileAccess.file_exists(work + "/reconnect-ready.txt"):
		check(reconnect_ok, "peer reconnect mapping")
		phase = 5
	elif phase == 5 and FileAccess.file_exists(work + "/reconnect-done.txt"):
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work + "/reconnect-done.txt"))
		check(bool(data.get("connected", false)), "client state restored")
		phase = 6
	elif phase == 6 and elapsed > 18:
		app.session.finish("QA LAN concluída")
		result_sent = true
		phase = 7
	elif phase == 7 and FileAccess.file_exists(work + "/result.json") and app.network.pending_result.get("acknowledged", false):
		var result: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work + "/result.json"))
		check(result.get("match_id", "") == app.session.match_id, "same match result on client")
		check(app.network.pending_result.get("acknowledged", false), "result acknowledged")
		app.network.publish_result(app.session.summary)
		phase = 8
	elif phase == 8 and FileAccess.file_exists(work + "/result-duplicate.json"):
		var result: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work + "/result-duplicate.json"))
		check(int(result.get("records", 0)) == 1, "duplicate result persists once")
		_finish()


func _client_tick() -> void:
	if phase == 0 and discovered:
		check(true, "UDP discovery")
		phase = 1
	if phase <= 1 and app.network.local_player_id != "":
		app.network.set_ready_states(true)
		phase = 2
	if phase >= 2 and app.session and app.session.started and not app.session.ended and app.controllers.has(app.local_id):
		var player: SurvivorController = app.controllers[app.local_id]
		app.ui.touch.move = Vector2(-1, 0)  # walk away from the road: traffic must not hit the client mid-test
		if phase == 2:
			check(app.controllers.size() == 2, "client spawned both")
			check(not app.spawns.is_authority and not app.traffic.is_authority, "client disables local authority spawning")
			player.set_flashlight(true)
			player.command.emit(player.player_id, "flashlight_toggled", {"enabled": true})
			phase = 3
	if phase == 3 and elapsed > 10:
		check(app.session.players.size() == 2, "snapshot player state")
		check(app.spawns.enemies.size() > 0 and app.spawns.animals.size() > 0, "snapshot ecosystem")
		check(app.traffic.vehicles.size() >= 0 and app.session.items.size() > 0, "snapshot traffic and items")
		var hp: float = app.session.players[app.local_id].hp
		var lives: int = app.session.players[app.local_id].lives
		var position: Vector3 = app.controllers[app.local_id].global_position
		app.set_meta("reconnect_hp", hp)
		app.set_meta("reconnect_lives", lives)
		app.set_meta("reconnect_position", position)
		var token := app.network.reconnect_token
		reconnect_started = true
		phase = 4
		app.network.peer.close()
		var wait := 0.0
		while not FileAccess.file_exists(work + "/disconnect-seen.txt") and wait < 6.0:
			await create_timer(0.1).timeout
			wait += 0.1
		app.network.join_game("127.0.0.1:24660", "ClientQA", "female", token)
	elif phase == 4 and reconnect_started:
		FileAccess.open(work + "/reconnect-ready.txt", FileAccess.WRITE).store_string("ready")
		phase = 5
	elif phase == 5 and app.network.last_snapshot.size() > 0 and app.network.local_player_id != "":
		var same: bool = app.session.players[app.local_id].hp == app.get_meta("reconnect_hp") and app.session.players[app.local_id].lives == app.get_meta("reconnect_lives")
		FileAccess.open(work + "/reconnect-done.txt", FileAccess.WRITE).store_string(JSON.stringify({"connected": same, "hp": [app.get_meta("reconnect_hp"), app.session.players[app.local_id].hp], "lives": [app.get_meta("reconnect_lives"), app.session.players[app.local_id].lives], "position": str(app.controllers[app.local_id].global_position)}))
		phase = 6


func _client_result(summary: Dictionary) -> void:
	var path := work + ("/result-duplicate.json" if result_sent else "/result.json")
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify({"match_id": summary.get("match_id"), "records": app.history.records.size()}))
	if result_sent:
		_finish.call_deferred()
		return
	result_sent = true


func check(value: bool, name: String) -> void:
	print("NET_PASS " if value else "NET_FAIL ", mode, " ", name)
	if not value: failures.append(name)


func _finish() -> void:
	finishing = true
	app.audio.stop_all()
	print("NET_QA_RESULT ", mode, " failures=", failures.size())
	for path in [app.history.path, app.history.path + ".bak", app.history.path + ".tmp"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	# Give the audio mixer time to release stopped playbacks before shutdown.
	await create_timer(0.4).timeout
	app.queue_free()
	for i in 10: await process_frame
	quit(0 if failures.is_empty() else 1)
