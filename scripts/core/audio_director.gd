class_name AudioDirector
extends Node

var _players: Dictionary = {}
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _duck := 0.0
var music_volume := 0.65
var ambience_volume := 0.8


func _ready() -> void:
	for bus in ["Music", "SFX", "Ambience", "Voice"]:
		if AudioServer.get_bus_index(bus) == -1: AudioServer.add_bus()
	_music = _loop("music", "Music")
	_ambience = _loop("wind", "Ambience")
	_rain = _loop("rain", "Ambience")
	_rain.volume_db = -60


func _loop(name: String, bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	var stream := load("res://assets/audio/%s.wav" % name).duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	player.stream = stream
	player.bus = bus
	add_child(player)
	player.play()
	return player


func stop_all() -> void:
	for child in get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
			child.stop()
			child.stream = null


func _exit_tree() -> void:
	stop_all()


func play_ui(name: String = "click") -> void:
	var player := AudioStreamPlayer.new()
	player.stream = load("res://assets/audio/%s.wav" % name)
	player.bus = "SFX"
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func play_at(name: String, position: Vector3, volume: float = 0.0) -> void:
	if not ResourceLoader.exists("res://assets/audio/%s.wav" % name): return
	var player := AudioStreamPlayer3D.new()
	player.stream = load("res://assets/audio/%s.wav" % name)
	player.bus = "SFX"
	player.volume_db = volume
	player.max_distance = 65
	player.unit_size = 7
	add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free)
	player.play()
	if name in ["pistol", "shotgun", "rifle", "thunder"]: _duck = 0.5


func update_climate(clock: WorldClock, delta: float) -> void:
	_duck = maxf(0.0, _duck - delta)
	_music.volume_db = -8.0 if _duck > 0.0 else -2.0
	_rain.volume_db = lerpf(_rain.volume_db, -8.0 if clock.weather in ["light_rain", "heavy_rain", "storm"] else -60.0, delta * 2.0)
	_ambience.volume_db = -6.0 + clock.wind * 3.0
