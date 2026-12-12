class_name Vfx
extends RefCounted
## One-shot and looping particle effects built in code (Compatibility renderer friendly).

static var _materials: Dictionary = {}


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


static var _dot: Texture2D


## Drops cached materials so nothing outlives the scene tree at shutdown.
static func release_cache() -> void:
	_materials.clear()
	_dot = null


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
	parent.add_child(p)
	p.global_position = position
	return p


static func _burst(p: CPUParticles3D) -> void:
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = true
	p.finished.connect(p.queue_free)


static func muzzle_flash(parent: Node, position: Vector3, direction: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color("ffc26b")
	light.light_energy = 3.2
	light.omni_range = 7.0
	parent.add_child(light)
	light.global_position = position + direction * 0.6
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.07)
	tween.tween_callback(light.queue_free)
	var sparks := _particles(parent, position + direction * 0.7, 10, 0.12, Color("ffd38a"), true, 0.16)
	sparks.direction = direction
	sparks.spread = 18.0
	sparks.initial_velocity_min = 4.0
	sparks.initial_velocity_max = 9.0
	sparks.gravity = Vector3.ZERO
	sparks.scale_amount_curve = _fade_curve()
	_burst(sparks)


static func projectile(parent: Node, start: Vector3, end: Vector3, speed: float = 150.0) -> Node3D:
	var bolt := Node3D.new()
	bolt.name = "VisibleProjectile"
	parent.add_child(bolt)
	bolt.global_position = start
	var distance := start.distance_to(end)
	if distance < 0.05:
		bolt.queue_free()
		return bolt
	bolt.look_at(end, Vector3.UP if absf((end - start).normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("ffe08a")
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.055
	head_mesh.height = 0.11
	head_mesh.radial_segments = 8
	head_mesh.rings = 4
	head.mesh = head_mesh
	head.material_override = glow
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.add_child(head)
	var trail := MeshInstance3D.new()
	var trail_mesh := CylinderMesh.new()
	trail_mesh.top_radius = 0.018
	trail_mesh.bottom_radius = 0.035
	trail_mesh.height = minf(0.85, distance * 0.35)
	trail_mesh.radial_segments = 6
	trail.mesh = trail_mesh
	trail.material_override = glow
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.rotation.x = PI * 0.5
	trail.position.z = trail_mesh.height * 0.5
	bolt.add_child(trail)
	bolt.set_meta("start", start)
	bolt.set_meta("end", end)
	var tween := bolt.create_tween()
	tween.tween_property(bolt, "global_position", end, clampf(distance / speed, 0.045, 0.5)).set_trans(Tween.TRANS_LINEAR)
	tween.tween_callback(bolt.queue_free)
	return bolt


static func impact(parent: Node, position: Vector3, normal: Vector3, flesh: bool, reduced_blood: bool) -> void:
	var color := Color("8e1414") if flesh and not reduced_blood else Color("8c8270")
	var p := _particles(parent, position, 18 if flesh else 10, 0.55, color, false, 0.12)
	p.direction = normal if normal != Vector3.ZERO else Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.2
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.color_ramp = _ramp([color, Color(color, 0.0)])
	_burst(p)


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
	var flames := _particles(parent, position + Vector3.UP * 0.35, 28, 0.75, Color("ff8a2a"), true, 0.55)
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
	var embers := _particles(parent, position + Vector3.UP * 0.5, 14, 2.2, Color("ffb050"), true, 0.06)
	embers.direction = Vector3.UP
	embers.spread = 25.0
	embers.initial_velocity_min = 0.6
	embers.initial_velocity_max = 1.6
	embers.gravity = Vector3(0.25, 0.5, 0)
	embers.color_ramp = _ramp([Color("ffcf70"), Color(1.0, 0.3, 0.05, 0.0)])
	embers.emitting = true
	var smoke := _particles(parent, position + Vector3.UP * 1.2, 10, 3.5, Color(0.2, 0.2, 0.2), false, 0.9)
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
	light.omni_range = 10.0
	parent.add_child(light)
	light.global_position = position + Vector3.UP * 0.9
	return light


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
