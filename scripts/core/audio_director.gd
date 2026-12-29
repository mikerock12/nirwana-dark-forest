class_name AudioDirector
extends Node
## Music with crossfades, ambience layers driven by time of day and weather,
## positional effects with variations, a voice limit and loud-event ducking.

const BUSES := ["Music", "SFX", "Ambience"]
const VARIANTS := {
	"hit": 3, "zombie_growl": 3, "enemy_hurt": 2, "thunder": 2,
	"step_grass": 4, "step_road": 4, "step_snow": 4,
}
const AMBIENCE := ["forest_day", "forest_night", "wind", "rain", "snow"]
const MUSIC_DB := -5.0
const MAX_VOICES := 32
const LOUD := ["pistol", "shotgun", "rifle", "thunder", "ui_start", "sting_life_lost"]

var music_volume := 0.65
var ambience_volume := 0.8
var current_music := ""
var _cache: Dictionary = {}
var _loop_cache: Dictionary = {}
var _attached: Array[AudioStreamPlayer3D] = []
var _music_players: Array[AudioStreamPlayer] = []
var _music_index := 0
var _music_tween: Tween
var _ambience: Dictionary = {}
var _ambience_level: Dictionary = {}
var _heartbeat: AudioStreamPlayer
var _heartbeat_level := 0.0
var _duck := 0.0
var _voices := 0
var _recent: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _last_lightning := 0
var _was_night := false
var _climate_ready := false
var _combat_hold := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	ensure_buses()
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = "Music"
		player.volume_db = -80.0
		add_child(player)
		_music_players.append(player)
	for layer in AMBIENCE:
		var player := AudioStreamPlayer.new()
		player.bus = "Ambience"
		player.stream = _loop_stream(layer)
		player.volume_db = -80.0
		add_child(player)
		_ambience[layer] = player
		_ambience_level[layer] = 0.0
	_heartbeat = AudioStreamPlayer.new()
	_heartbeat.bus = "SFX"
	_heartbeat.stream = _loop_stream("heartbeat")
	_heartbeat.volume_db = -80.0
	add_child(_heartbeat)


static func ensure_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) == -1:
			var index := AudioServer.bus_count
			AudioServer.add_bus(index)
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, "Master")
	var music := AudioServer.get_bus_index("Music")
	if AudioServer.get_bus_effect_count(music) == 0:
		AudioServer.add_bus_effect(music, AudioEffectAmplify.new())
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		# A short, damped forest reverb glues the positional effects together.
		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.5
		reverb.damping = 0.65
		reverb.spread = 0.8
		reverb.dry = 1.0
		reverb.wet = 0.1
		AudioServer.add_bus_effect(sfx, reverb)
	var amb := AudioServer.get_bus_index("Ambience")
	if AudioServer.get_bus_effect_count(amb) == 0:
		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 18000.0
		AudioServer.add_bus_effect(amb, lpf)


func _stream(name: String) -> AudioStream:
	if _cache.has(name): return _cache[name]
	var path := "res://assets/audio/%s.ogg" % name
	var stream: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_cache[name] = stream
	return stream


func _loop_stream(name: String) -> AudioStream:
	if _loop_cache.has(name): return _loop_cache[name]
	var stream := _stream(name)
	if stream is AudioStreamOggVorbis:
		stream = stream.duplicate()
		stream.loop = true
	_loop_cache[name] = stream
	return stream


func _resolve(name: String) -> String:
	if VARIANTS.has(name): return "%s_%d" % [name, _rng.randi_range(1, int(VARIANTS[name]))]
	return name


func has_sound(name: String) -> bool:
	return _stream(_resolve(name)) != null


# ------------------------------------------------------------------ music

func play_music(name: String, fade: float = 2.5) -> void:
	if name == current_music: return
	current_music = name
	if _music_tween and _music_tween.is_valid(): _music_tween.kill()
	var old := _music_players[_music_index]
	_music_index = 1 - _music_index
	var next := _music_players[_music_index]
	_music_tween = create_tween().set_parallel(true)
	_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if name != "":
		next.stream = _loop_stream("music_" + name)
		next.volume_db = -60.0
		next.play()
		_music_tween.tween_property(next, "volume_db", MUSIC_DB, fade).set_trans(Tween.TRANS_SINE)
	if old.playing:
		_music_tween.tween_property(old, "volume_db", -60.0, fade).set_trans(Tween.TRANS_SINE)
		_music_tween.chain().tween_callback(old.stop)


func stop_music(fade: float = 1.5) -> void:
	play_music("", fade)


# ------------------------------------------------------------------ effects

func play_ui(name: String = "ui_click", volume_db: float = 0.0) -> void:
	var stream := _stream(_resolve(name))
	if stream == null or _voices >= MAX_VOICES: return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = "SFX"
	player.volume_db = volume_db
	_start(player, name)


func play_at(name: String, position: Vector3, volume_db: float = 0.0, max_distance: float = 60.0, pitch_spread: float = 0.06) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_recent.get(name, -1000)) < 35: return
	var stream := _stream(_resolve(name))
	if stream == null or _voices >= MAX_VOICES: return
	_recent[name] = now
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = "SFX"
	player.volume_db = volume_db
	player.max_distance = max_distance
	player.unit_size = 7.0
	player.pitch_scale = 1.0 + _rng.randf_range(-pitch_spread, pitch_spread)
	player.position = position
	_start(player, name)


func _start(player: Node, name: String) -> void:
	_voices += 1
	add_child(player)
	player.finished.connect(func():
		_voices -= 1
		player.queue_free()
	)
	player.play()
	for loud in LOUD:
		if name.begins_with(loud):
			_duck = 0.7
			break


## A looping 3D emitter (campfire, car engine) owned by `parent`.
func attach_loop(parent: Node3D, name: String, volume_db: float = 0.0, max_distance: float = 30.0) -> AudioStreamPlayer3D:
	var stream := _loop_stream(name)
	if stream == null: return null
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = "SFX"
	player.volume_db = volume_db
	player.max_distance = max_distance
	player.unit_size = 5.0
	parent.add_child(player)
	player.play(_rng.randf_range(0.0, 1.5))
	_attached.append(player)
	return player


func set_low_health(amount: float) -> void:
	_heartbeat_level = clampf(amount, 0.0, 1.0)


func stop_all() -> void:
	for child in get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
			child.stop()
	for player in _attached:
		if is_instance_valid(player): player.stop()
	_attached.clear()
	_heartbeat_level = 0.0
	current_music = ""


func _exit_tree() -> void:
	for player in _attached:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	stop_all()
	for child in get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
			child.stream = null
	_loop_cache.clear()
	_cache.clear()


# ------------------------------------------------------------------ world

func leave_world() -> void:
	_climate_ready = false
	_heartbeat_level = 0.0
	for layer in AMBIENCE: _ambience_level[layer] = 0.0


## danger: 0..1 from nearby hunting monsters.
func update_world(clock: WorldClock, delta: float, danger: float, sheltered: bool = false) -> void:
	var amb := AudioServer.get_bus_index("Ambience")
	if amb >= 0 and AudioServer.get_bus_effect_count(amb) > 0:
		var lpf := AudioServer.get_bus_effect(amb, 0) as AudioEffectLowPassFilter
		if lpf:
			var target_hz := 950.0 if sheltered else 18000.0
			lpf.cutoff_hz = lerpf(lpf.cutoff_hz, target_hz, clampf(delta * 5.0, 0.0, 1.0))
	var day := clock.daylight()
	var raining: float = {"light_rain": 0.55, "heavy_rain": 0.9, "storm": 1.0}.get(clock.weather, 0.0)
	var snowing: float = {"snow": 0.75, "blizzard": 1.0}.get(clock.weather, 0.0)
	var targets := {
		"forest_day": day * (1.0 - raining * 0.7) * (1.0 - snowing * 0.8) * 0.9,
		"forest_night": (1.0 - day) * (1.0 - raining * 0.6) * (1.0 - snowing * 0.7),
		"wind": clampf(0.25 + clock.wind * 0.45 + (0.35 if clock.weather in ["storm", "blizzard"] else 0.0), 0.0, 1.0),
		"rain": raining,
		"snow": snowing,
	}
	for layer in AMBIENCE:
		var level: float = _ambience_level[layer]
		level = move_toward(level, float(targets[layer]), delta * 0.25)
		_ambience_level[layer] = level
		var player: AudioStreamPlayer = _ambience[layer]
		if level > 0.005:
			if not player.playing: player.play(_rng.randf_range(0.0, 10.0))
			player.volume_db = linear_to_db(level) - 3.0
		elif player.playing:
			player.stop()
	if clock.lightning_id != _last_lightning:
		var first := _last_lightning == 0 and not _climate_ready
		_last_lightning = clock.lightning_id
		if not first:
			get_tree().create_timer(_rng.randf_range(0.35, 1.6)).timeout.connect(func(): play_ui("thunder", -2.0))
	var night := clock.is_night()
	if _climate_ready and night != _was_night:
		play_ui("sting_night" if night else "sting_day", -8.0)
	_was_night = night
	_climate_ready = true
	# Music follows the situation, with a hold so combat does not flicker.
	if danger > 0.45: _combat_hold = 9.0
	else: _combat_hold = maxf(0.0, _combat_hold - delta)
	var track := "day"
	if _combat_hold > 0.0: track = "combat"
	elif clock.season == "winter" or snowing > 0.0: track = "winter"
	elif night or day < 0.35: track = "night"
	play_music(track, 3.0 if track != "combat" else 1.2)


func _process(delta: float) -> void:
	_duck = maxf(0.0, _duck - delta)
	var music := AudioServer.get_bus_index("Music")
	if music >= 0 and AudioServer.get_bus_effect_count(music) > 0:
		var amplify := AudioServer.get_bus_effect(music, 0) as AudioEffectAmplify
		if amplify:
			amplify.volume_db = lerpf(amplify.volume_db, -7.0 if _duck > 0.0 else 0.0, 1.0 - exp(-(10.0 if _duck > 0.0 else 1.5) * delta))
	var target := -80.0 if _heartbeat_level <= 0.01 else linear_to_db(_heartbeat_level) - 2.0
	if _heartbeat_level > 0.01 and not _heartbeat.playing: _heartbeat.play()
	elif _heartbeat_level <= 0.01 and _heartbeat.playing and _heartbeat.volume_db < -60.0: _heartbeat.stop()
	_heartbeat.volume_db = lerpf(_heartbeat.volume_db, target, 1.0 - exp(-4.0 * delta))
	_heartbeat.pitch_scale = 1.0 + _heartbeat_level * 0.35
