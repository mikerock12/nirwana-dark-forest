extends SceneTree

var app: GameApp
var seconds := 60.0
var report_path := "reports/performance-windows.json"
var started := 0
var frames: Array[int] = []
var previous := 0
var finished := false


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="): seconds = maxf(1.0, float(arg.trim_prefix("--seconds=")))
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	_run.call_deferred()


func _run() -> void:
	app = GameApp.new()
	root.add_child(app)
	app.settings.values["tutorial_seen"] = true
	app._start_match(7419, {"ranked": false}, [{"id": "host", "name": "PerformanceQA", "character": "female", "connected": true}])
	started = Time.get_ticks_msec()
	previous = Time.get_ticks_usec()
	print("PERFORMANCE_START seconds=", seconds)


func _process(_delta: float) -> bool:
	if finished: return false
	var now := Time.get_ticks_usec()
	frames.append(now - previous)
	previous = now
	if Time.get_ticks_msec() - started >= int(seconds * 1000):
		_finish()
	return false


func _finish() -> void:
	finished = true
	frames.sort()
	var sum := 0
	for frame in frames: sum += frame
	var result := {
		"seconds": seconds, "frames": frames.size(), "fps_average": frames.size() / seconds,
		"frame_us_p50": _percentile(0.50), "frame_us_p95": _percentile(0.95), "frame_us_p99": _percentile(0.99),
		"frame_us_average": sum / maxi(1, frames.size()),
		"memory_static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"rendering": "Compatibility",
		"device": "Intel HD Graphics 530 / ANGLE",
		"headless": DisplayServer.get_name() == "headless",
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_path).get_base_dir())
	FileAccess.open(report_path, FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	print("PERFORMANCE_RESULT ", JSON.stringify(result))
	app.audio.stop_all()
	app.queue_free()
	for i in 10: await process_frame
	quit()


func _percentile(value: float) -> int:
	if frames.is_empty(): return 0
	return frames[mini(frames.size() - 1, floori((frames.size() - 1) * value))]
