class_name EnvironmentDirector
extends Node3D

var environment: Environment
var sky_material: ShaderMaterial
var sun: DirectionalLight3D
var moon_light: DirectionalLight3D
var moon: MeshInstance3D
var rain: CPUParticles3D
var snow: CPUParticles3D
var world: ForestWorld
var quality := "medium"
var reduce_flashes := false
var _last_lightning := 0
var _flash := 0.0
var _snow_amount := 0.0
var _last_season := ""


func build(target_world: ForestWorld, profile: String, flashes_reduced: bool) -> void:
	world = target_world
	quality = profile
	reduce_flashes = flashes_reduced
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
	environment.fog_enabled = true
	environment.fog_height = 0.0
	environment.fog_height_density = 0.0
	sun = DirectionalLight3D.new()
	_setup_shadows(sun)
	add_child(sun)
	moon_light = DirectionalLight3D.new()
	moon_light.light_color = Color("9ebee5")
	_setup_shadows(moon_light)
	add_child(moon_light)
	_build_moon()
	rain = _particles(true)
	snow = _particles(false)
	add_child(rain)
	add_child(snow)


## Crisp, close shadows: most of the shadow map is spent on the first metres around the camera, where
## characters, cars and props stand. Low quality keeps the blob contact shadows only.
func _setup_shadows(light: DirectionalLight3D) -> void:
	light.shadow_enabled = quality != "low"
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality == "high" else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_max_distance = 90.0 if quality == "high" else 55.0
	light.directional_shadow_split_1 = 0.12 if quality == "high" else 0.22
	light.directional_shadow_blend_splits = true
	light.shadow_bias = 0.04
	light.shadow_normal_bias = 1.2
	light.shadow_blur = 0.8
	light.shadow_opacity = 0.92


func _build_moon() -> void:
	moon = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 7.0
	sphere.height = 14.0
	sphere.radial_segments = 32
	sphere.rings = 16
	moon.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("e4e6ce")
	mat.emission_enabled = true
	mat.emission = Color("c7d7d4")
	mat.emission_energy_multiplier = 1.6
	moon.material_override = mat
	add_child(moon)


func _particles(is_rain: bool) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = (900 if is_rain else 700) if quality != "low" else (320 if is_rain else 260)
	particles.lifetime = 1.0 if is_rain else 4.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(20, 3, 20) if is_rain else Vector3(16, 4, 16)
	particles.direction = Vector3(-0.08, -1, 0.04)
	particles.spread = 3.0 if is_rain else 25.0
	particles.initial_velocity_min = 16.0 if is_rain else 1.2
	particles.initial_velocity_max = 22.0 if is_rain else 2.3
	particles.gravity = Vector3(0, -8 if is_rain else -0.4, 0)
	var mat := MeshTools.material(Color(0.65, 0.78, 0.9, 0.48) if is_rain else Color(0.9, 0.94, 1.0, 0.8))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if is_rain:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.018, 0.35, 0.018)
		mesh.material = mat
		particles.mesh = mesh
	else:
		var mesh := SphereMesh.new()
		mesh.radius = 0.035
		mesh.height = 0.07
		mesh.radial_segments = 6
		mesh.rings = 2
		mesh.material = mat
		particles.mesh = mesh
	particles.emitting = false
	return particles


func snow_cover() -> float:
	return _snow_amount


func update_from_clock(clock: WorldClock, delta: float, camera_position: Vector3) -> void:
	if environment == null:
		return
	var day := clock.daylight()
	var cloud := 0.0
	if clock.weather in ["overcast", "light_rain", "heavy_rain", "storm", "snow", "blizzard"]: cloud = 0.65
	elif clock.weather == "partly_cloudy": cloud = 0.25
	var blend := smoothstep(0.0, 1.0, clock.weather_transition)
	var fog_target := 0.0015
	if clock.weather == "fog": fog_target = 0.042
	elif clock.weather in ["heavy_rain", "storm", "snow"]: fog_target = 0.02
	elif clock.weather == "blizzard": fog_target = 0.065
	environment.fog_enabled = clock.weather in ["fog", "blizzard", "heavy_rain", "storm"]
	environment.fog_density = lerpf(environment.fog_density, fog_target, blend * delta * 2.0)
	environment.fog_light_color = Color("839da2").lerp(Color("101c2a"), 1.0 - day)
	environment.ambient_light_color = Color("c4d1c6").lerp(Color("597393"), 1.0 - day)
	environment.ambient_light_energy = lerpf(0.32, 0.42, day) * (1.0 - cloud * 0.25)
	sky_material.set_shader_parameter("daylight", day)
	sky_material.set_shader_parameter("storm", cloud)
	var angle := (clock.hours / 24.0) * TAU - PI * 0.5
	# A DirectionalLight shines along its -Z: a negative pitch points it down (noon = -PI/2).
	sun.rotation = Vector3(-angle, -0.35, 0.0)
	sun.light_color = Color("ffd09a").lerp(Color("fff4d6"), day)
	sun.light_energy = day * 0.82 * (1.0 - cloud * 0.55)
	sun.visible = day > 0.01
	moon_light.rotation = Vector3(-(angle + PI), 0.2, 0.0)
	moon_light.light_energy = (1.0 - day) * 0.42 * (1.0 - cloud * 0.45)
	moon_light.visible = day < 0.99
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
	rain.emitting = raining
	snow.emitting = snowing
	rain.position = camera_position + Vector3.UP * 7.0
	snow.position = camera_position + Vector3.UP * 7.0
	_snow_amount = move_toward(_snow_amount, 1.0 if snowing else 0.0, delta * 0.012)
	if world:
		world.flicker_fires(Time.get_ticks_msec() * 0.001)
		world.set_daylight(day)
		world.set_weather(1.0 if raining else 0.0, _snow_amount)
		if _last_season != clock.season:
			_last_season = clock.season
			world.set_season(clock.season, _snow_amount)
