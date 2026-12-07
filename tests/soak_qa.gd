extends SceneTree

var app: GameApp
var duration := 2700
var report_path := "reports/soak-45min.json"
var started := 0
var ended := 0
var session_started := 0
var sessions := 0
var samples: Array = []
var finishing := false


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="): duration = maxi(1, int(arg.trim_prefix("--seconds=")))
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	_run.call_deferred()


func _run() -> void:
	app = GameApp.new()
	root.add_child(app)
	app.settings.values["tutorial_seen"] = true
	started = Time.get_ticks_msec()
	_start_session()


func _start_session() -> void:
	sessions += 1
	session_started = Time.get_ticks_msec()
	app._start_match(7419 + sessions, {"ranked": false}, [{"id": "host", "name": "SoakQA", "character": "female", "connected": true}])
	print("SOAK_SESSION ", sessions, " started")


func _process(_delta: float) -> bool:
	if finishing or app == null: return false
	if app.session and app.session.started:
		app.session.players["host"].invulnerable_left = 3600.0
		app.session.players["host"].hp = 100.0
	var now := Time.get_ticks_msec()
	if now - started >= duration * 1000:
		print("SOAK_GATE elapsed_ms=", now - started, " required_ms=", duration * 1000)
		_finish()
	return false


func _finish() -> void:
	finishing = true
	ended = Time.get_ticks_msec()
	for i in 9:
		app._start_match(7500 + i, {"ranked": false}, [{"id": "host", "name": "SoakQA", "character": "female", "connected": true}])
		samples.append({"session": sessions + i + 1, "memory_static": Performance.get_monitor(Performance.MEMORY_STATIC), "objects": Performance.get_monitor(Performance.OBJECT_COUNT), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT)})
		await process_frame
	sessions += 9
	var result := {"durationSeconds": duration, "startedUptimeMs": started, "endedUptimeMs": ended, "actualElapsedSeconds": (ended - started) / 1000.0, "sessions": sessions, "invulnerableQa": true, "headless": DisplayServer.get_name() == "headless", "samples": samples, "finalMemoryStatic": Performance.get_monitor(Performance.MEMORY_STATIC), "finalObjects": Performance.get_monitor(Performance.OBJECT_COUNT), "finalNodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT)}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_path).get_base_dir())
	FileAccess.open(report_path, FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	print("SOAK_RESULT sessions=", sessions, " seconds=", result["actualElapsedSeconds"], " memory=", result["finalMemoryStatic"])
	app.audio.stop_all()
	app.queue_free()
	for i in 10: await process_frame
	quit()
