class_name VehicleActor
extends Node3D
## Road traffic. Every model is a generic, procedurally built vehicle class (no real brands):
## sedan, classic compact, van, sports car, muscle car, pickup, bus, lorry and a road grader.

signal impacted(vehicle: VehicleActor, target: Node, damage: float)

## size = width, height, length. speed = cruise range in m/s. pitch = engine sound pitch.
const TYPES := [
	{"id": "sedan", "size": Vector3(1.85, 1.45, 4.4), "speed": Vector2(16, 27), "pitch": 1.0, "weight": 18},
	{"id": "compact", "size": Vector3(1.6, 1.5, 4.0), "speed": Vector2(13, 20), "pitch": 1.22, "weight": 12},
	{"id": "van", "size": Vector3(1.8, 2.0, 4.5), "speed": Vector2(12, 19), "pitch": 1.12, "weight": 10},
	{"id": "sports", "size": Vector3(1.95, 1.15, 4.5), "speed": Vector2(26, 36), "pitch": 1.45, "weight": 8},
	{"id": "muscle", "size": Vector3(1.95, 1.3, 4.9), "speed": Vector2(22, 32), "pitch": 0.82, "weight": 8},
	{"id": "pickup", "size": Vector3(1.95, 1.75, 5.2), "speed": Vector2(15, 24), "pitch": 0.92, "weight": 12},
	{"id": "bus", "size": Vector3(2.5, 3.1, 11.0), "speed": Vector2(11, 16), "pitch": 0.66, "weight": 7},
	{"id": "truck", "size": Vector3(2.45, 3.3, 9.0), "speed": Vector2(12, 18), "pitch": 0.62, "weight": 10},
	{"id": "grader", "size": Vector3(2.45, 3.0, 8.4), "speed": Vector2(5, 8), "pitch": 0.55, "weight": 4},
]
const PAINTS := [Color("56313a"), Color("294b57"), Color("595b4c"), Color("a32a22"), Color("d9b234"), Color("e5e1d4"), Color("2f6e3e"), Color("1f2a44"), Color("7c8a92"), Color("c4622d")]
## Every wheel mesh is built with its bottom at this local height. Spawn here so the tyre meets the road slab.
const CONTACT_Y := 0.04

var entity_id := ""
var direction := 1
var speed := 20.0
## Desired speed; `speed` drops below it when queuing behind a slower vehicle.
var cruise := 20.0
var variant := 0
var paint := 0
var is_authority := true
var network_target := Vector3.ZERO
var has_network_target := false
var headlights: Array[SpotLight3D] = []
var wheels: Array[MeshInstance3D] = []
var hit_targets: Dictionary = {}
var stopped := false
var engine: AudioStreamPlayer3D
var _careful := false
var _body: StandardMaterial3D
static var _shared_mats: Dictionary = {}


static func _shared_material(key: String, color: Color, roughness: float, metallic: float = 0.0, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key]
	var mat := MeshTools.material(color, roughness, metallic)
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_shared_mats[key] = mat
	return mat


static func release_shared_materials() -> void:
	_shared_mats.clear()


func setup(id: String, lane: int, model_variant: int, seed_value: int, paint_index: int = -1) -> void:
	entity_id = id
	direction = lane
	variant = clampi(model_variant, 0, TYPES.size() - 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_careful = rng.randf() < 0.38
	paint = paint_index if paint_index >= 0 else rng.randi() % PAINTS.size()
	var range_speed: Vector2 = TYPES[variant]["speed"]
	cruise = rng.randf_range(range_speed.x, range_speed.y)
	speed = cruise
	_build_visual()


func kind() -> String:
	return TYPES[variant]["id"]


func dimensions() -> Vector3:
	return TYPES[variant]["size"]


## Lateral lane position: the grader crawls along the shoulder so faster traffic can pass it.
static func road_height() -> float:
	return ForestWorld.ROAD_SURFACE_Y - CONTACT_Y


static func lane_x(lane: int, model_variant: int) -> float:
	return lane * (4.75 if TYPES[clampi(model_variant, 0, TYPES.size() - 1)]["id"] == "grader" else 2.75)


static func pick_variant(rng: RandomNumberGenerator) -> int:
	var total := 0
	for t in TYPES: total += int(t["weight"])
	var roll := rng.randi_range(1, total)
	for i in TYPES.size():
		roll -= int(TYPES[i]["weight"])
		if roll <= 0: return i
	return 0


func _build_visual() -> void:
	var color: Color = PAINTS[paint % PAINTS.size()]
	match kind():
		"bus": color = [Color("d9a92c"), Color("2c5d8c"), Color("e5e1d4")][paint % 3]
		"grader": color = Color("e0a526")
		"sports": color = [Color("b3201c"), Color("e6c21e"), Color("1f2a44"), Color("e5e1d4")][paint % 4]
	_body = _shared_material("body_" + color.to_html(), color, 0.30, 0.38)
	var m := {
		"body": _body,
		"metal": _shared_material("metal", Color("151b1e"), 0.25, 0.65),
		"chrome": _shared_material("chrome", Color("b9c0c2"), 0.15, 0.9),
		"glass": _shared_material("glass", Color("263e49"), 0.12, 0.55),
		"tire": _shared_material("tire", Color("111313"), 0.92),
		"white": _shared_material("white", Color("e8e4d8"), 0.4),
		"cargo": _shared_material("cargo", Color("b9b4a6"), 0.7),
	}
	var size := dimensions()
	var half := size.z * 0.5
	match kind():
		"sedan": _sedan(m, size)
		"compact": _compact(m, size)
		"van": _van(m, size)
		"sports": _sports(m, size)
		"muscle": _muscle(m, size)
		"pickup": _pickup(m, size)
		"bus": _bus(m, size)
		"truck": _truck(m, size)
		"grader": _grader(m, size)
	_lights(size, half)
	_batch_static_parts()
	_contact_shadow(size)
	rotation.y = 0 if direction < 0 else PI
	engine = AudioStreamPlayer3D.new()
	var stream := load("res://assets/audio/engine.ogg").duplicate() as AudioStreamOggVorbis
	stream.loop = true
	engine.stream = stream
	engine.bus = "SFX"
	engine.pitch_scale = float(TYPES[variant]["pitch"])
	engine.volume_db = -4.0 + (3.0 if kind() in ["bus", "truck", "grader", "muscle"] else 0.0)
	engine.max_distance = 60.0 if kind() in ["bus", "truck", "muscle", "sports"] else 48.0
	engine.unit_size = 8
	add_child(engine)
	engine.play()


func _wheel(m: Dictionary, x: float, z: float, radius: float, width: float = 0.22) -> void:
	var wheel := MeshTools.cylinder(self, radius, width, Vector3(x, radius + 0.04, z), m["tire"], 16)
	wheel.rotation.z = PI * 0.5
	wheels.append(wheel)
	MeshTools.cylinder(wheel, radius * 0.45, width + 0.02, Vector3.ZERO, m["chrome"], 10)


func _four_wheels(m: Dictionary, size: Vector3, radius: float, front: float, rear: float) -> void:
	for x in [-size.x * 0.49, size.x * 0.49]:
		_wheel(m, x, -size.z * front, radius)
		_wheel(m, x, size.z * rear, radius)


func _bumpers(m: Dictionary, size: Vector3, y: float) -> void:
	MeshTools.box(self, Vector3(size.x + 0.06, 0.15, 0.22), Vector3(0, y, -size.z * 0.5), m["metal"])
	MeshTools.box(self, Vector3(size.x + 0.06, 0.15, 0.22), Vector3(0, y, size.z * 0.5), m["metal"])


func _sedan(m: Dictionary, size: Vector3) -> void:
	MeshTools.box(self, Vector3(size.x, 0.55, size.z), Vector3(0, 0.62, 0), m["body"])
	var cabin := MeshTools.box(self, Vector3(size.x * 0.88, 0.62, 2.2), Vector3(0, 1.17, 0.25), m["glass"])
	cabin.scale = Vector3(0.94, 1, 1)
	MeshTools.box(self, Vector3(size.x * 0.86, 0.06, 2.0), Vector3(0, 1.5, 0.25), m["body"])
	_bumpers(m, size, 0.43)
	_four_wheels(m, size, 0.34, 0.32, 0.32)


## Rounded classic compact: domed body, round wings, small rear-engine silhouette.
func _compact(m: Dictionary, size: Vector3) -> void:
	MeshTools.sphere(self, 1.0, Vector3(0, 0.78, 0), m["body"], Vector3(size.x * 0.5, 0.48, size.z * 0.5))
	MeshTools.sphere(self, 1.0, Vector3(0, 1.08, 0.2), m["glass"], Vector3(size.x * 0.42, 0.44, size.z * 0.27))
	MeshTools.sphere(self, 1.0, Vector3(0, 1.12, 0.2), m["body"], Vector3(size.x * 0.4, 0.42, size.z * 0.22))
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			MeshTools.sphere(self, 0.42, Vector3(x * size.x * 0.42, 0.55, z * size.z * 0.3), m["body"], Vector3(0.7, 0.75, 1.15))
	_bumpers(m, Vector3(size.x * 0.9, 0, size.z * 0.98), 0.42)
	_four_wheels(m, size, 0.33, 0.3, 0.3)


## Boxy classic van: flat nose, two-tone paint, side windows.
func _van(m: Dictionary, size: Vector3) -> void:
	MeshTools.box(self, Vector3(size.x, 0.85, size.z), Vector3(0, 0.78, 0), m["body"])
	MeshTools.box(self, Vector3(size.x, 0.75, size.z - 0.25), Vector3(0, 1.57, 0.1), m["white"])
	MeshTools.box(self, Vector3(size.x * 0.9, 0.48, 0.06), Vector3(0, 1.55, -size.z * 0.5 + 0.03), m["glass"])
	for x in [-1.0, 1.0]:
		for z in [-1.0, 0.2, 1.4]:
			MeshTools.box(self, Vector3(0.04, 0.42, 0.95), Vector3(x * size.x * 0.5, 1.6, z), m["glass"])
	var badge := MeshTools.sphere(self, 0.2, Vector3(0, 1.05, -size.z * 0.5), m["white"], Vector3(1.0, 1.0, 0.15))
	badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bumpers(m, size, 0.45)
	_four_wheels(m, size, 0.34, 0.36, 0.34)


## Low wedge sports car with a rear wing.
func _sports(m: Dictionary, size: Vector3) -> void:
	MeshTools.box(self, Vector3(size.x, 0.42, size.z), Vector3(0, 0.5, 0), m["body"])
	var nose := MeshTools.box(self, Vector3(size.x * 0.96, 0.2, 1.6), Vector3(0, 0.68, -size.z * 0.3), m["body"])
	nose.rotation.x = 0.12
	var canopy := MeshTools.box(self, Vector3(size.x * 0.78, 0.4, 1.7), Vector3(0, 0.88, 0.25), m["glass"])
	canopy.rotation.x = -0.06
	MeshTools.box(self, Vector3(size.x * 0.95, 0.05, 0.38), Vector3(0, 1.07, size.z * 0.5 - 0.2), m["metal"])
	for x in [-0.7, 0.7]:
		MeshTools.box(self, Vector3(0.06, 0.3, 0.08), Vector3(x, 0.92, size.z * 0.5 - 0.2), m["metal"])
	for x in [-1.0, 1.0]:
		MeshTools.box(self, Vector3(0.05, 0.2, 0.7), Vector3(x * size.x * 0.5, 0.62, 0.5), m["metal"])  # side intakes
	_four_wheels(m, size, 0.33, 0.32, 0.3)


## Long-hood muscle car with racing stripes and fat rear tyres.
func _muscle(m: Dictionary, size: Vector3) -> void:
	MeshTools.box(self, Vector3(size.x, 0.6, size.z), Vector3(0, 0.62, 0), m["body"])
	MeshTools.box(self, Vector3(size.x * 0.84, 0.5, 1.7), Vector3(0, 1.16, 0.55), m["glass"])
	MeshTools.box(self, Vector3(size.x * 0.82, 0.06, 1.5), Vector3(0, 1.43, 0.55), m["body"])
	for x in [-0.2, 0.2]:
		MeshTools.box(self, Vector3(0.2, 0.02, size.z * 0.98), Vector3(x, 0.93, 0), m["white"])
	MeshTools.box(self, Vector3(0.6, 0.14, 0.9), Vector3(0, 1.0, -size.z * 0.28), m["metal"])  # hood scoop
	_bumpers(m, size, 0.45)
	for x in [-size.x * 0.49, size.x * 0.49]:
		_wheel(m, x, -size.z * 0.33, 0.34)
		_wheel(m, x, size.z * 0.31, 0.37, 0.3)


func _pickup(m: Dictionary, size: Vector3) -> void:
	MeshTools.box(self, Vector3(size.x, 0.6, size.z), Vector3(0, 0.75, 0), m["body"])
	MeshTools.box(self, Vector3(size.x * 0.92, 0.7, 1.8), Vector3(0, 1.4, -0.45), m["glass"])
	MeshTools.box(self, Vector3(size.x * 0.92, 0.07, 1.7), Vector3(0, 1.77, -0.45), m["body"])
	for x in [-1.0, 1.0]:
		MeshTools.box(self, Vector3(0.08, 0.35, 2.0), Vector3(x * size.x * 0.46, 1.22, size.z * 0.27), m["body"])
	MeshTools.box(self, Vector3(size.x * 0.92, 0.35, 0.08), Vector3(0, 1.22, size.z * 0.5 - 0.05), m["body"])
	_bumpers(m, size, 0.5)
	_four_wheels(m, size, 0.4, 0.33, 0.3)


func _bus(m: Dictionary, size: Vector3) -> void:
	MeshTools.box(self, Vector3(size.x, size.y - 0.45, size.z), Vector3(0, 0.45 + (size.y - 0.45) * 0.5, 0), m["body"])
	for x in [-1.0, 1.0]:
		for i in 8:
			MeshTools.box(self, Vector3(0.04, 0.78, 1.05), Vector3(x * size.x * 0.5, 2.15, -size.z * 0.5 + 1.3 + i * 1.22), m["glass"])
		MeshTools.box(self, Vector3(0.03, 0.12, size.z * 0.96), Vector3(x * size.x * 0.5, 1.45, 0), m["white"])
	MeshTools.box(self, Vector3(size.x * 0.92, 1.1, 0.06), Vector3(0, 2.05, -size.z * 0.5), m["glass"])
	MeshTools.box(self, Vector3(size.x * 0.7, 0.28, 0.05), Vector3(0, 2.8, -size.z * 0.5 - 0.01), m["metal"])
	_bumpers(m, size, 0.5)
	for x in [-size.x * 0.47, size.x * 0.47]:
		_wheel(m, x, -size.z * 0.36, 0.5, 0.3)
		_wheel(m, x, size.z * 0.3, 0.5, 0.3)


func _truck(m: Dictionary, size: Vector3) -> void:
	var cab_len := 2.3
	var cab_z := -size.z * 0.5 + cab_len * 0.5
	var box_len := size.z - cab_len - 0.3
	MeshTools.box(self, Vector3(size.x, 2.0, cab_len), Vector3(0, 1.5, cab_z), m["body"])
	MeshTools.box(self, Vector3(size.x * 0.9, 0.8, 0.06), Vector3(0, 1.95, -size.z * 0.5), m["glass"])
	MeshTools.box(self, Vector3(size.x * 0.8, 0.5, 0.06), Vector3(0, 0.95, -size.z * 0.5 - 0.01), m["chrome"])  # grille
	MeshTools.box(self, Vector3(size.x, 2.7, box_len), Vector3(0, 1.95, cab_z + cab_len * 0.5 + 0.3 + box_len * 0.5), m["cargo"])
	MeshTools.box(self, Vector3(size.x * 0.5, 0.3, size.z - 0.5), Vector3(0, 0.45, 0.1), m["metal"])  # chassis
	MeshTools.cylinder(self, 0.07, 1.6, Vector3(size.x * 0.45, 2.6, cab_z + cab_len * 0.45), m["chrome"], 8)  # exhaust stack
	_bumpers(m, size, 0.55)
	for x in [-size.x * 0.46, size.x * 0.46]:
		_wheel(m, x, -size.z * 0.38, 0.52, 0.32)
		_wheel(m, x, size.z * 0.18, 0.52, 0.32)
		_wheel(m, x, size.z * 0.34, 0.52, 0.32)


## Road grader: long yellow frame, cab over the rear axles and a mid-mounted blade.
func _grader(m: Dictionary, size: Vector3) -> void:
	var half := size.z * 0.5
	MeshTools.box(self, Vector3(0.6, 0.45, size.z * 0.75), Vector3(0, 1.4, -size.z * 0.1), m["body"])  # gooseneck frame
	MeshTools.box(self, Vector3(size.x * 0.9, 1.0, 2.6), Vector3(0, 1.35, half - 1.5), m["body"])  # engine deck
	MeshTools.box(self, Vector3(size.x * 0.75, 1.3, 1.5), Vector3(0, 2.3, half - 2.9), m["glass"])  # cab
	MeshTools.box(self, Vector3(size.x * 0.8, 0.08, 1.7), Vector3(0, 3.0, half - 2.9), m["body"])
	var blade := MeshTools.box(self, Vector3(3.2, 0.55, 0.12), Vector3(0, 0.55, -0.3), m["metal"])
	blade.rotation.y = 0.35
	MeshTools.cylinder(self, 0.45, 0.1, Vector3(0, 0.95, -0.3), m["metal"], 12)  # blade circle
	MeshTools.box(self, Vector3(0.12, 0.12, 0.5), Vector3(0, 3.15, half - 2.9), MeshTools.material(Color("e8651d"), 0.4))  # beacon
	for x in [-size.x * 0.46, size.x * 0.46]:
		_wheel(m, x, -half + 0.6, 0.6, 0.34)
		_wheel(m, x, half - 2.2, 0.6, 0.34)
		_wheel(m, x, half - 0.8, 0.6, 0.34)


func _lights(size: Vector3, half: float) -> void:
	var lamp_mat := _shared_material("headlamp", Color("fff0bd"), 0.25, 0.0, Color("ffe2a1"), 2.8)
	var lamp_y := clampf(size.y * 0.42, 0.62, 1.1)
	var lamp_x := size.x * 0.33
	for x in [-lamp_x, lamp_x]:
		if kind() == "compact":
			MeshTools.sphere(self, 0.13, Vector3(x, 0.78, -half + 0.05), lamp_mat)
		else:
			MeshTools.box(self, Vector3(0.32, 0.19, 0.08), Vector3(x, lamp_y, -half - 0.03), lamp_mat)
		var light := SpotLight3D.new()
		light.position = Vector3(x, lamp_y + 0.02, -half)
		light.rotation.x = -0.08
		light.spot_range = 34
		light.spot_angle = 42
		light.light_energy = 2.6
		light.shadow_enabled = false
		add_child(light)
		headlights.append(light)
	var tail := _shared_material("taillamp", Color("7c1616"), 0.3, 0.0, Color("d82d22"), 1.6)
	for x in [-lamp_x, lamp_x]:
		MeshTools.box(self, Vector3(0.28, 0.17, 0.08), Vector3(x, lamp_y, half), tail)


func _contact_shadow(size: Vector3) -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(size.x * 1.35, size.z * 1.12)
	var shadow := MeshInstance3D.new()
	shadow.name = "ContactShadow"
	shadow.mesh = quad
	shadow.material_override = CharacterVisual.contact_shadow_material()
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position.y = 0.04
	add_child(shadow)


## Technique 21 (Draw call batching): merges all static chassis sub-parts sharing a material into
## 1 multi-surface ArrayMesh per vehicle while preserving rotating wheels and headlights intact.
func _batch_static_parts() -> void:
	var by_mat: Dictionary = {}
	var to_remove: Array[MeshInstance3D] = []
	for child in get_children():
		if not child is MeshInstance3D or child in wheels:
			continue
		var mi := child as MeshInstance3D
		if mi.mesh == null or mi.material_override == null:
			continue
		var mat: Material = mi.material_override
		if not by_mat.has(mat):
			by_mat[mat] = []
		by_mat[mat].append(mi)
		to_remove.append(mi)
	if to_remove.size() <= 1:
		return
	var merged := ArrayMesh.new()
	var mats: Array[Material] = []
	for mat in by_mat:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi in by_mat[mat]:
			var m: MeshInstance3D = mi
			var arrays := m.mesh.surface_get_arrays(0)
			if arrays.is_empty(): continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			var xf := m.transform
			var nbasis := xf.basis.inverse().transposed()
			if indices is PackedInt32Array and (indices as PackedInt32Array).size() > 0:
				for idx in indices:
					if idx < norms.size():
						st.set_normal((nbasis * norms[idx]).normalized())
					if uvs is PackedVector2Array and idx < (uvs as PackedVector2Array).size():
						st.set_uv(uvs[idx])
					st.add_vertex(xf * verts[idx])
			else:
				for vi in verts.size():
					if vi < norms.size():
						st.set_normal((nbasis * norms[vi]).normalized())
					if uvs is PackedVector2Array and vi < (uvs as PackedVector2Array).size():
						st.set_uv(uvs[vi])
					st.add_vertex(xf * verts[vi])
		merged = st.commit(merged)
		mats.append(mat)
	for s in mats.size():
		merged.surface_set_material(s, mats[s])
	var body_node := MeshInstance3D.new()
	body_node.name = "VehicleChassisBatched"
	body_node.mesh = merged
	body_node.visibility_range_end = 260.0
	add_child(body_node)
	for mi in to_remove:
		mi.free()


func _physics_process(delta: float) -> void:
	if stopped:
		return
	if not is_authority:
		if has_network_target:
			# Extrapolate slightly along the lane and smoothly track snapshots at 60 Hz.
			network_target.z += direction * speed * delta
			if global_position.distance_to(network_target) > 12.0:
				global_position = network_target
			else:
				global_position = global_position.lerp(network_target, 1.0 - exp(-18.0 * delta))
			for wheel in wheels:
				wheel.rotate_x(speed * delta / 0.4)
		return
	var actual_speed := speed
	if _careful:
		var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, global_position + Vector3.UP + -global_basis.z * (13.0 + dimensions().z * 0.5), 1 | 2 | 4 | 8)
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty(): actual_speed *= 0.25
	global_position.z += direction * actual_speed * delta
	for wheel in wheels:
		wheel.rotate_x(actual_speed * delta / 0.4)
	var size := dimensions()
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x - 0.1, minf(size.y, 2.6) - 0.2, size.z - 0.2)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(global_basis, global_position + Vector3.UP * (shape.size.y * 0.5 + 0.15))
	query.collision_mask = 2 | 4 | 8
	var hits := get_world_3d().direct_space_state.intersect_shape(query, 16)
	for hit in hits:
		var target: Node = hit.get("collider")
		if target == null or hit_targets.has(target.get_instance_id()): continue
		hit_targets[target.get_instance_id()] = true
		var mass := 1.6 if kind() in ["bus", "truck", "grader"] else 1.0
		var damage := clampf((actual_speed - 4.0) * 6.5 * mass, 0.0, 160.0)
		if damage > 0.0: impacted.emit(self, target, damage)


func _exit_tree() -> void:
	for child in get_children():
		if child is AudioStreamPlayer3D:
			child.stop()
			child.stream = null


func set_night(night: bool, camera_pos: Vector3 = Vector3.INF) -> void:
	var near := true
	if night and camera_pos.is_finite():
		near = global_position.distance_squared_to(camera_pos) < 95.0 * 95.0
	var active := night and near
	for light in headlights:
		light.visible = active


func apply_snapshot(data: Dictionary) -> void:
	speed = float(data.get("speed", speed))
	var p: Variant = data.get("position", [0, 0, 0])
	if p is Array and p.size() == 3:
		var target_pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		if not has_network_target:
			global_position = target_pos
		network_target = target_pos
		has_network_target = true


func snapshot() -> Dictionary:
	return {"id": entity_id, "position": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)], "direction": direction, "speed": snappedf(speed, 0.1), "variant": variant, "paint": paint}
