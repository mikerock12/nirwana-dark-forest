class_name EnvironmentDirector
extends Node3D

var environment: Environment
var sky_material: ShaderMaterial
var sun: DirectionalLight3D
var moon_light: DirectionalLight3D
var moon: MeshInstance3D
var rain: CPUParticles3D
var snow: CPUParticles3D
var motes: CPUParticles3D
var world: ForestWorld
var quality := "medium"
var reduce_flashes := false
var bloom_enabled := true
var color_grading_enabled := true
var fog_atmosphere_enabled := true
var _last_lightning := 0
var _flash := 0.0
var _snow_amount := 0.0
var _last_season := ""


func build(target_world: ForestWorld, profile: String, flashes_reduced: bool, settings_values: Dictionary = {}) -> void:
	world = target_world
	quality = profile
	reduce_flashes = flashes_reduced
	bloom_enabled = bool(settings_values.get("bloom_enabled", false)) and quality == "high"
	color_grading_enabled = bool(settings_values.get("color_grading_enabled", true))
	var world_env := WorldEnvironment.new()
	environment = Environment.new()
	world_env.environment = environment
	add_child(world_env)
	var sky := Sky.new()
	sky_material = ShaderMaterial.new()
	sky_material.shader = load("res://assets/shaders/forest_sky.gdshader")
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.04
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_density = 0.0038
	environment.fog_sky_affect = 0.32
	environment.fog_height = 0.0
	environment.fog_height_density = 0.0
	_apply_post_fx()
	sun = DirectionalLight3D.new()
	_setup_shadows(sun)
	add_child(sun)
	moon_light = DirectionalLight3D.new()
	moon_light.light_color = Color("93b7e4")
	_setup_shadows(moon_light)
	add_child(moon_light)
	_build_moon()
	rain = _particles(true)
	snow = _particles(false)
	motes = _ambient_motes()
	add_child(rain)
	add_child(snow)
	add_child(motes)


func apply_settings(values: Dictionary) -> void:
	reduce_flashes = bool(values.get("reduce_flashes", false))
	bloom_enabled = bool(values.get("bloom_enabled", false))
	color_grading_enabled = bool(values.get("color_grading_enabled", true))
	_apply_post_fx()


func apply_feature_overrides(overrides: Dictionary) -> void:
	if overrides.has("bloom"):
		bloom_enabled = str(overrides["bloom"]) != "0"
	if overrides.has("color_grading"):
		color_grading_enabled = str(overrides["color_grading"]) != "0"
	if overrides.has("fog"):
		fog_atmosphere_enabled = str(overrides["fog"]) != "0"
	if overrides.has("shadows"):
		var s_on := str(overrides["shadows"]) != "0"
		if sun: sun.shadow_enabled = s_on
		if moon_light: moon_light.shadow_enabled = s_on
	_apply_post_fx()


func _apply_post_fx() -> void:
	if environment == null: return
	# Technique 17: Controlled Bloom (Glow) — highlights flashlight lens, campfires, muzzle flashes & moon without blowout.
	environment.glow_enabled = bloom_enabled
	environment.glow_normalized = true
	environment.glow_intensity = 0.34
	environment.glow_strength = 0.72
	environment.glow_bloom = 0.08
	environment.glow_hdr_threshold = 1.05
	environment.glow_hdr_scale = 1.6
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# Technique 18: Cinematic Survival Horror Color Grading (shadows remain readable on mobile).
	environment.adjustment_enabled = color_grading_enabled
	environment.adjustment_brightness = 1.03
	environment.adjustment_contrast = 1.05
	environment.adjustment_saturation = 1.02


## Crisp, close shadows: tuned cascades, bias, and normal bias to prevent striping & peter-panning (Technique 07).
func _setup_shadows(light: DirectionalLight3D) -> void:
	light.shadow_enabled = quality != "low"
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality == "high" else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_max_distance = 85.0 if quality == "high" else 52.0
	light.directional_shadow_split_1 = 0.14 if quality == "high" else 0.25
	light.directional_shadow_blend_splits = true
	light.shadow_bias = 0.032
	light.shadow_normal_bias = 1.35
	light.shadow_blur = 1.15
	light.shadow_opacity = 0.88


func _build_moon() -> void:
	moon = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 7.5
	sphere.height = 15.0
	sphere.radial_segments = 24
	sphere.rings = 12
	moon.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("eceee0")
	mat.emission_enabled = true
	mat.emission = Color("d5e4e8")
	mat.emission_energy_multiplier = 1.9
	moon.material_override = mat
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(moon)


## Lightweight textured quad weather particles (Technique 12: replaces 12-tri BoxMesh & SphereMesh).
func _particles(is_rain: bool) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = (520 if is_rain else 420) if quality != "low" else (200 if is_rain else 180)
	particles.lifetime = 0.85 if is_rain else 3.8
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(17, 3, 17) if is_rain else Vector3(15, 4, 15)
	particles.direction = Vector3(-0.08, -1, 0.04)
	particles.spread = 2.5 if is_rain else 24.0
	particles.initial_velocity_min = 17.0 if is_rain else 1.2
	particles.initial_velocity_max = 23.0 if is_rain else 2.2
	particles.gravity = Vector3(0, -8 if is_rain else -0.35, 0)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if is_rain:
		mat.albedo_texture = load("res://assets/textures/rain_streak.png")
		mat.albedo_color = Color(0.76, 0.86, 0.95, 0.52)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		var quad := QuadMesh.new()
		quad.size = Vector2(0.055, 0.52)
		quad.material = mat
		particles.mesh = quad
	else:
		mat.albedo_texture = load("res://assets/textures/snow_flake.png")
		mat.albedo_color = Color(0.92, 0.96, 1.0, 0.82)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		var quad := QuadMesh.new()
		quad.size = Vector2(0.09, 0.09)
		quad.material = mat
		particles.mesh = quad
	particles.emitting = false
	return particles


## Subtle floating forest spores / dusk fireflies near the player for horror atmosphere.
func _ambient_motes() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 36 if quality != "low" else 12
	p.lifetime = 4.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(14, 3.0, 14)
	p.direction = Vector3(0, 0.3, 0)
	p.spread = 180.0
	p.initial_velocity_min = 0.12
	p.initial_velocity_max = 0.35
	p.gravity = Vector3(0, 0.04, 0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = load("res://assets/textures/snow_flake.png")
	mat.albedo_color = Color(0.85, 0.92, 0.65, 0.45)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.075)
	quad.material = mat
	p.mesh = quad
	p.emitting = false
	return p


func snow_cover() -> float:
	return _snow_amount


func update_from_clock(clock: WorldClock, delta: float, camera_position: Vector3) -> void:
	if environment == null:
		return
	var day := clock.daylight()
	var twilight := clampf(1.0 - absf(day - 0.32) * 3.1, 0.0, 1.0)
	var cloud := 0.0
	if clock.weather in ["overcast", "light_rain", "heavy_rain", "storm", "snow", "blizzard"]: cloud = 0.68
	elif clock.weather == "partly_cloudy": cloud = 0.28
	var blend := smoothstep(0.0, 1.0, clock.weather_transition)

	# Always-on atmospheric depth fog (Technique 13: distant horizon separation without washing out near ground).
	var base_fog := lerpf(0.0068, 0.0036, day)
	var fog_target := base_fog
	if clock.weather == "fog":
		fog_target = 0.026
	elif clock.weather == "light_rain":
		fog_target = 0.0095
	elif clock.weather in ["heavy_rain", "storm", "snow"]:
		fog_target = 0.0155
	elif clock.weather == "blizzard":
		fog_target = 0.048
	if fog_atmosphere_enabled:
		environment.fog_enabled = true
		environment.fog_density = lerpf(environment.fog_density, fog_target, clampf(blend * delta * 2.5, 0.0, 1.0))
	else:
		environment.fog_enabled = clock.weather in ["fog", "blizzard", "heavy_rain", "storm"]
		environment.fog_density = lerpf(environment.fog_density, fog_target if environment.fog_enabled else 0.0015, clampf(blend * delta * 2.0, 0.0, 1.0))
	environment.fog_height_density = 0.0

	var day_fog_col := Color("8ca0a4").lerp(Color("b6866a"), twilight * 0.42)
	var night_fog_col := Color("122232")
	var fog_col := day_fog_col.lerp(night_fog_col, 1.0 - day)
	environment.fog_light_color = fog_col
	environment.fog_light_energy = lerpf(0.82, 1.0, day)
	environment.fog_sun_scatter = lerpf(0.08, 0.32, day) * (1.0 - cloud * 0.7)
	environment.ambient_light_color = Color("c4d2c6").lerp(Color("5b789b"), 1.0 - day)
	environment.ambient_light_energy = lerpf(0.36, 0.44, day) * (1.0 - cloud * 0.22)
	if color_grading_enabled:
		environment.adjustment_contrast = lerpf(1.06, 1.04, day)
		environment.adjustment_saturation = lerpf(0.96, 1.02, day) * (1.0 - cloud * 0.06)

	var angle := (clock.hours / 24.0) * TAU - PI * 0.5
	sun.rotation = Vector3(-angle, -0.35, 0.0)
	var sun_col := Color("ffad66").lerp(Color("fff1d2"), smoothstep(0.1, 0.85, day))
	sun.light_color = sun_col
	sun.light_energy = day * 0.92 * (1.0 - cloud * 0.52)
	sun.visible = day > 0.01
	moon_light.rotation = Vector3(-(angle + PI), 0.2, 0.0)
	moon_light.light_energy = (1.0 - day) * 0.44 * (1.0 - cloud * 0.42)
	moon_light.visible = day < 0.99

	sky_material.set_shader_parameter("daylight", day)
	sky_material.set_shader_parameter("storm", cloud)
	sky_material.set_shader_parameter("twilight", twilight)
	sky_material.set_shader_parameter("sun_dir", (-sun.global_basis.z).normalized())
	sky_material.set_shader_parameter("moon_dir", (-moon_light.global_basis.z).normalized())

	var orbit := Basis(Vector3.UP, -0.4) * Vector3(cos(angle + PI) * 240.0, sin(angle + PI) * 240.0, -120.0)
	moon.position = camera_position + orbit
	moon.visible = day < 0.85
	var phase_scale := absf(float(clock.moon_phase - 4)) / 4.0
	moon.scale = Vector3(maxf(0.06, 1.0 - phase_scale), 1.0, 1.0)

	_flash = maxf(0.0, _flash - delta * 4.0)
	if clock.lightning_id != _last_lightning:
		_last_lightning = clock.lightning_id
		if not reduce_flashes: _flash = 1.0
	if _flash > 0.0:
		sun.light_energy += _flash * 3.0
		environment.ambient_light_energy += _flash * 0.7

	var raining: bool = clock.weather in ["light_rain", "heavy_rain", "storm"]
	var snowing: bool = clock.weather in ["snow", "blizzard"]
	# N1b shelter check: pause rain/snow emission directly over camera when sheltered inside a cabin!
	var sheltered: bool = world != null and world.is_sheltered(camera_position)
	rain.emitting = raining and not sheltered
	snow.emitting = snowing and not sheltered
	rain.position = camera_position + Vector3.UP * 7.5
	snow.position = camera_position + Vector3.UP * 7.5
	if motes and quality != "low":
		motes.emitting = (not raining) and (not snowing) and (day < 0.65)
		motes.position = camera_position + Vector3.UP * 1.4
	_snow_amount = move_toward(_snow_amount, 1.0 if snowing else 0.0, delta * 0.012)
	if world:
		var wet_val: float = {"light_rain": 0.62, "heavy_rain": 0.92, "storm": 1.0}.get(clock.weather, 0.0)
		world.flicker_fires(Time.get_ticks_msec() * 0.001, camera_position)
		world.set_daylight(day, fog_col)
		world.set_weather(wet_val, _snow_amount, 0.25 + clock.wind * 0.85)
		if _last_season != clock.season:
			_last_season = clock.season
			world.set_season(clock.season, _snow_amount)
