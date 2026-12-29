class_name Vfx
extends RefCounted
## One-shot and looping particle effects built in code (Compatibility renderer friendly).
## Technique 25: Object pooling for projectiles, muzzle flash lights, sparks, and impacts
## with shared cached meshes/materials to eliminate combat frame-time spikes.

static var _materials: Dictionary = {}
static var _dot: Texture2D
static var _bolt_head_mesh: SphereMesh
static var _bolt_trail_mesh: CylinderMesh
static var _bolt_glow_mat: StandardMaterial3D
static var _bolt_pool: Array[Node3D] = []
static var _flash_light_pool: Array[OmniLight3D] = []
static var _burst_pool: Dictionary = {}
static var pooling_enabled := true
const MAX_POOL_BOLTS := 24
const MAX_POOL_LIGHTS := 8
const MAX_POOL_BURSTS := 12


static func _material(color: Color, additive: bool) -> StandardMaterial3D:
	var key := "%s-%s" % [color.to_html(), additive]
	if _materials.has(key): return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.albedo_texture = _soft_dot()
	mat.no_depth_test = false
	_materials[key] = mat
	return mat


## Drops cached materials and pooled nodes so nothing outlives the scene tree at shutdown.
static func release_cache() -> void:
	for bolt in _bolt_pool:
		if is_instance_valid(bolt): bolt.queue_free()
	_bolt_pool.clear()
	for light in _flash_light_pool:
		if is_instance_valid(light): light.queue_free()
	_flash_light_pool.clear()
	for key in _burst_pool:
		for p in _burst_pool[key]:
			if is_instance_valid(p): p.queue_free()
	_burst_pool.clear()
	_materials.clear()
	_dot = null
	_bolt_head_mesh = null
	_bolt_trail_mesh = null
	_bolt_glow_mat = null


static func _soft_dot() -> Texture2D:
	if _dot: return _dot
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 64
	_dot = texture
	return _dot


static func _ramp(colors: Array) -> Gradient:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0]) if colors.size() == 2 else PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray(colors)
	return gradient


static func _particles(parent: Node, position: Vector3, amount: int, lifetime: float, color: Color, additive: bool, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = _material(color, additive)
	p.mesh = quad
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = position
	return p


static func _acquire_burst(parent: Node, pool_key: String, position: Vector3, amount: int, lifetime: float, color: Color, additive: bool, size: float) -> CPUParticles3D:
	if pooling_enabled and _burst_pool.has(pool_key):
		var bucket: Array = _burst_pool[pool_key]
		while not bucket.is_empty():
			var candidate: Variant = bucket.pop_back()
			if is_instance_valid(candidate):
				var p: CPUParticles3D = candidate
				if p.get_parent() != parent:
					if p.get_parent(): p.get_parent().remove_child(p)
					parent.add_child(p)
				p.visible = true
				p.emitting = false
				p.global_position = position
				p.set_meta("pool_key", pool_key)
				return p
	var created := _particles(parent, position, amount, lifetime, color, additive, size)
	created.set_meta("pool_key", pool_key)
	return created


static func _burst(p: CPUParticles3D, use_pool: bool = false) -> void:
	p.one_shot = true
	p.explosiveness = 0.95
	p.restart()
	p.emitting = true
	for conn in p.finished.get_connections():
		p.finished.disconnect(conn["callable"])
	if use_pool and pooling_enabled:
		p.finished.connect(func():
			if not is_instance_valid(p): return
			p.emitting = false
			p.visible = false
			var key := str(p.get_meta("pool_key", ""))
			if key.is_empty():
				p.queue_free()
				return
			if not _burst_pool.has(key): _burst_pool[key] = []
			if (_burst_pool[key] as Array).size() < MAX_POOL_BURSTS:
				(_burst_pool[key] as Array).append(p)
			else:
				p.queue_free()
		)
	else:
		p.finished.connect(p.queue_free)


static func _acquire_flash_light(parent: Node) -> OmniLight3D:
	if pooling_enabled:
		while not _flash_light_pool.is_empty():
			var light: OmniLight3D = _flash_light_pool.pop_back()
			if is_instance_valid(light):
				if light.get_parent() != parent:
					if light.get_parent(): light.get_parent().remove_child(light)
					parent.add_child(light)
				light.visible = true
				return light
	var created := OmniLight3D.new()
	created.light_color = Color("ffc26b")
	created.omni_range = 7.5
	created.shadow_enabled = false
	parent.add_child(created)
	return created


static func muzzle_flash(parent: Node, position: Vector3, direction: Vector3) -> void:
	var light := _acquire_flash_light(parent)
	light.light_energy = 3.4
	light.global_position = position + direction * 0.6
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.07)
	tween.tween_callback(func():
		if not is_instance_valid(light): return
		if pooling_enabled and _flash_light_pool.size() < MAX_POOL_LIGHTS:
			light.visible = false
			_flash_light_pool.append(light)
		else:
			light.queue_free()
	)
	var sparks := _acquire_burst(parent, "muzzle", position + direction * 0.7, 10, 0.12, Color("ffd38a"), true, 0.16)
	sparks.direction = direction
	sparks.spread = 18.0
	sparks.initial_velocity_min = 4.0
	sparks.initial_velocity_max = 9.0
	sparks.gravity = Vector3.ZERO
	sparks.scale_amount_curve = _fade_curve()
	_burst(sparks, true)


static func _ensure_bolt_resources() -> void:
	if _bolt_glow_mat == null:
		_bolt_glow_mat = StandardMaterial3D.new()
		_bolt_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_bolt_glow_mat.albedo_color = Color("ffe08a")
		_bolt_glow_mat.emission_enabled = true
		_bolt_glow_mat.emission = Color("ffcf68")
		_bolt_glow_mat.emission_energy_multiplier = 2.2
	if _bolt_head_mesh == null:
		_bolt_head_mesh = SphereMesh.new()
		_bolt_head_mesh.radius = 0.055
		_bolt_head_mesh.height = 0.11
		_bolt_head_mesh.radial_segments = 8
		_bolt_head_mesh.rings = 4
	if _bolt_trail_mesh == null:
		_bolt_trail_mesh = CylinderMesh.new()
		_bolt_trail_mesh.top_radius = 0.018
		_bolt_trail_mesh.bottom_radius = 0.035
		_bolt_trail_mesh.height = 0.85
		_bolt_trail_mesh.radial_segments = 6


static func _acquire_bolt(parent: Node) -> Node3D:
	_ensure_bolt_resources()
	if pooling_enabled:
		while not _bolt_pool.is_empty():
			var pooled: Node3D = _bolt_pool.pop_back()
			if is_instance_valid(pooled):
				if pooled.get_parent() != parent:
					if pooled.get_parent(): pooled.get_parent().remove_child(pooled)
					parent.add_child(pooled)
				pooled.name = "VisibleProjectile"
				pooled.visible = true
				return pooled
	var bolt := Node3D.new()
	bolt.name = "VisibleProjectile"
	var head := MeshInstance3D.new()
	head.name = "Head"
	head.mesh = _bolt_head_mesh
	head.material_override = _bolt_glow_mat
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.add_child(head)
	var trail := MeshInstance3D.new()
	trail.name = "Trail"
	trail.mesh = _bolt_trail_mesh
	trail.material_override = _bolt_glow_mat
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.rotation.x = PI * 0.5
	bolt.add_child(trail)
	parent.add_child(bolt)
	return bolt


static func projectile(parent: Node, start: Vector3, end: Vector3, speed: float = 150.0) -> Node3D:
	var distance := start.distance_to(end)
	if distance < 0.05:
		var dummy := Node3D.new()
		dummy.queue_free()
		return dummy
	var bolt := _acquire_bolt(parent)
	bolt.global_position = start
	bolt.look_at(end, Vector3.UP if absf((end - start).normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT)
	var trail := bolt.get_node_or_null("Trail") as MeshInstance3D
	if trail:
		var trail_len := minf(0.85, distance * 0.35)
		trail.scale = Vector3(1.0, trail_len / 0.85, 1.0)
		trail.position.z = trail_len * 0.5
	bolt.set_meta("start", start)
	bolt.set_meta("end", end)
	var tween := bolt.create_tween()
	tween.tween_property(bolt, "global_position", end, clampf(distance / speed, 0.045, 0.5)).set_trans(Tween.TRANS_LINEAR)
	tween.tween_callback(func():
		if not is_instance_valid(bolt): return
		if pooling_enabled and _bolt_pool.size() < MAX_POOL_BOLTS:
			bolt.visible = false
			bolt.name = "PooledProjectile"
			_bolt_pool.append(bolt)
		else:
			bolt.queue_free()
	)
	return bolt


static func impact(parent: Node, position: Vector3, normal: Vector3, flesh: bool, reduced_blood: bool) -> void:
	var is_blood := flesh and not reduced_blood
	var color := Color("8e1414") if is_blood else Color("8c8270")
	var key := "impact_flesh" if is_blood else "impact_dust"
	var p := _acquire_burst(parent, key, position, 18 if flesh else 10, 0.55, color, false, 0.12)
	p.direction = normal if normal != Vector3.ZERO else Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.2
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.color_ramp = _ramp([color, Color(color, 0.0)])
	_burst(p, true)


static func monster_death(parent: Node, position: Vector3, tint: Color) -> void:
	var smoke := _particles(parent, position + Vector3.UP * 0.6, 26, 1.8, Color(0.12, 0.10, 0.12), false, 1.1)
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.5
	smoke.direction = Vector3.UP
	smoke.spread = 35.0
	smoke.initial_velocity_min = 0.6
	smoke.initial_velocity_max = 1.6
	smoke.gravity = Vector3(0, 0.6, 0)
	smoke.scale_amount_curve = _grow_curve()
	smoke.color_ramp = _ramp([Color(0.18, 0.14, 0.18, 0.85), Color(0.10, 0.08, 0.10, 0.0)])
	_burst(smoke)
	var embers := _particles(parent, position + Vector3.UP * 0.9, 22, 1.2, tint, true, 0.14)
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = 0.4
	embers.direction = Vector3.UP
	embers.spread = 60.0
	embers.initial_velocity_min = 1.0
	embers.initial_velocity_max = 3.0
	embers.gravity = Vector3(0, 1.2, 0)
	embers.color_ramp = _ramp([tint, Color(tint, 0.0)])
	_burst(embers)


static func sparkle(parent: Node, position: Vector3, color: Color, amount: int = 24) -> void:
	var p := _particles(parent, position + Vector3.UP * 0.2, amount, 1.1, color, true, 0.13)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.55
	p.emission_ring_inner_radius = 0.35
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 1.8
	p.gravity = Vector3.ZERO
	p.color_ramp = _ramp([color, Color(color, 0.0)])
	_burst(p)


## Flames, embers and smoke above a campfire, plus a flickering light.
static func campfire(parent: Node, position: Vector3) -> OmniLight3D:
	return campfire_group(parent, position)["light"]


static func campfire_group(parent: Node, position: Vector3) -> Dictionary:
	var flames := _particles(parent, position + Vector3.UP * 0.35, 22, 0.75, Color("ff8a2a"), true, 0.55)
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 0.22
	flames.direction = Vector3.UP
	flames.spread = 12.0
	flames.initial_velocity_min = 0.8
	flames.initial_velocity_max = 1.6
	flames.gravity = Vector3(0, 0.8, 0)
	flames.scale_amount_curve = _fade_curve()
	flames.color_ramp = _ramp([Color("ffd27a"), Color("ff6a1f"), Color(0.6, 0.12, 0.05, 0.0)])
	flames.emitting = true
	var embers := _particles(parent, position + Vector3.UP * 0.5, 10, 2.2, Color("ffb050"), true, 0.06)
	embers.direction = Vector3.UP
	embers.spread = 25.0
	embers.initial_velocity_min = 0.6
	embers.initial_velocity_max = 1.6
	embers.gravity = Vector3(0.25, 0.5, 0)
	embers.color_ramp = _ramp([Color("ffcf70"), Color(1.0, 0.3, 0.05, 0.0)])
	embers.emitting = true
	var smoke := _particles(parent, position + Vector3.UP * 1.2, 8, 3.5, Color(0.2, 0.2, 0.2), false, 0.9)
	smoke.direction = Vector3.UP
	smoke.spread = 10.0
	smoke.initial_velocity_min = 0.5
	smoke.initial_velocity_max = 0.9
	smoke.gravity = Vector3(0.3, 0.15, 0)
	smoke.scale_amount_curve = _grow_curve()
	smoke.color_ramp = _ramp([Color(0.25, 0.24, 0.23, 0.35), Color(0.2, 0.2, 0.2, 0.0)])
	smoke.emitting = true
	var light := OmniLight3D.new()
	light.light_color = Color("ff9c45")
	light.light_energy = 2.4
	light.omni_range = 11.0
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = position + Vector3.UP * 0.9
	return {"light": light, "emitters": [flames, embers, smoke]}


static func _fade_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.15))
	return curve


static func _grow_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(1.0, 1.0))
	return curve
