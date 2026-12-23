class_name GroundClutter
extends Node3D
## Dense ground detail streamed in square chunks around the camera: grass tufts, ferns, fallen
## leaves, pebbles, twigs and mushrooms. Chunks are deterministic per world seed, so every client
## sees the same ground, and only the chunks near the player exist (constant cost on mobile).

const CHUNK := 24.0
const RADIUS := 2
const BASE_COUNTS := {"grass": 150, "fern": 12, "leaf": 70, "pebble": 26, "twig": 14, "mushroom": 5}

var world: ForestWorld
var density := 1.0
var material: StandardMaterial3D
var chunks: Dictionary = {}
var _meshes: Dictionary = {}
var _center := Vector2i(999999, 999999)
var _season := "autumn"
var _snow := 0.0


func setup(target_world: ForestWorld, quality: String) -> void:
	world = target_world
	density = {"low": 0.45, "medium": 1.0, "high": 1.4}.get(quality, 1.0)
	material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_meshes = {
		"grass": _tuft(5, 0.05, 0.42, 0.0),
		"fern": _tuft(7, 0.11, 0.5, 0.55),
		"leaf": _leaf(),
		"pebble": _pebble(),
		"twig": _twig(),
		"mushroom": _mushroom(),
	}


## Rebuilds the chunk ring when the focus moves into another chunk.
func update_focus(point: Vector3) -> void:
	if world == null: return
	var cell := Vector2i(floori(point.x / CHUNK), floori(point.z / CHUNK))
	if cell == _center: return
	_center = cell
	for key in chunks.keys():
		var offset: Vector2i = key - cell
		if absi(offset.x) > RADIUS + 1 or absi(offset.y) > RADIUS + 1:
			chunks[key].queue_free()
			chunks.erase(key)
	for dz in range(-RADIUS, RADIUS + 1):
		for dx in range(-RADIUS, RADIUS + 1):
			var key := cell + Vector2i(dx, dz)
			if not chunks.has(key): chunks[key] = _build_chunk(key)


func set_season(season: String, snow: float) -> void:
	if season != _season and not chunks.is_empty():  # colours are baked per chunk: rebuild them
		for chunk in chunks.values(): chunk.queue_free()
		chunks.clear()
		_center = Vector2i(999999, 999999)
	_season = season
	_snow = snow
	if material:
		material.albedo_color = Color.WHITE.lerp(Color("e8eef0"), clampf(snow, 0.0, 1.0) * 0.8)


func instance_count() -> int:
	var total := 0
	for chunk in chunks.values():
		for child in chunk.get_children():
			total += (child as MultiMeshInstance3D).multimesh.instance_count
	return total


func _build_chunk(cell: Vector2i) -> Node3D:
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [cell.x, cell.y]
	add_child(node)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.world_seed, cell.x, cell.y])
	var origin := Vector2(cell.x * CHUNK, cell.y * CHUNK)
	for kind in BASE_COUNTS:
		var transforms: Array[Transform3D] = []
		var colors: Array[Color] = []
		var wanted := int(round(float(BASE_COUNTS[kind]) * density * (1.3 if kind == "leaf" and _season == "autumn" else 1.0)))
		for i in wanted:
			var x := origin.x + rng.randf() * CHUNK
			var z := origin.y + rng.randf() * CHUNK
			if absf(x) < 7.2 or absf(x) > 470.0 or absf(z) > 470.0: continue  # road and map edge
			var y := world.surface_height_at(x, z)
			if y < -1.0: continue  # river bed
			var point := Vector3(x, y, z)
			if world.is_sheltered(point + Vector3.UP * 0.5): continue
			transforms.append(_placement(kind, point, rng))
			colors.append(_tint(kind, rng))
		if transforms.is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _meshes[kind]
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
			mm.set_instance_color(i, colors[i])
		var instance := MultiMeshInstance3D.new()
		instance.name = kind
		instance.multimesh = mm
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(instance)
	return node


func _placement(kind: String, point: Vector3, rng: RandomNumberGenerator) -> Transform3D:
	var yaw := Basis(Vector3.UP, rng.randf() * TAU)
	var slope := Basis.IDENTITY
	if world != null and kind in ["leaf", "pebble", "twig"]:
		var up := world.surface_normal_at(point.x, point.z)
		if absf(up.dot(Vector3.UP)) < 0.9999:
			slope = Basis(Vector3.UP.cross(up).normalized(), acos(clampf(Vector3.UP.dot(up), -1.0, 1.0)))
	match kind:
		"grass": return Transform3D(yaw.scaled(Vector3.ONE * rng.randf_range(0.6, 1.5)), point)
		"fern": return Transform3D(yaw.scaled(Vector3.ONE * rng.randf_range(0.9, 1.7)), point)
		"leaf":
			var tilt := Basis(Vector3.RIGHT, rng.randf_range(-0.15, 0.15))
			return Transform3D((slope * yaw * tilt).scaled(Vector3.ONE * rng.randf_range(0.7, 1.4)), point + Vector3.UP * 0.012)
		"pebble":
			var s := rng.randf_range(0.06, 0.2)
			return Transform3D((slope * yaw).scaled(Vector3(s * rng.randf_range(0.9, 1.4), s * 0.55, s)), point)
		"twig":
			var roll := Basis(Vector3.FORWARD, rng.randf_range(-0.06, 0.06))
			return Transform3D((slope * yaw * roll).scaled(Vector3.ONE * rng.randf_range(0.6, 1.5)), point + Vector3.UP * 0.012)
		_: return Transform3D(yaw.scaled(Vector3.ONE * rng.randf_range(0.7, 1.3)), point)


func _tint(kind: String, rng: RandomNumberGenerator) -> Color:
	var shade := rng.randf_range(0.82, 1.12)
	var base: Color
	match kind:
		"grass", "fern":
			base = {"spring": Color("5a8a3a"), "summer": Color("4a7432"), "autumn": Color("76783c"), "winter": Color("6d7a6e")}.get(_season, Color("5a7a3a"))
			if rng.randf() < 0.25: base = base.lerp(Color("a39552"), 0.5)
		"leaf":
			base = [Color("8e5428"), Color("a07032"), Color("74401e"), Color("a88a42"), Color("62482a")][rng.randi() % 5]
		"pebble": base = Color("8a8a84").lerp(Color("6e665c"), rng.randf())
		"twig": base = Color("5e4630").lerp(Color("7a5c3c"), rng.randf())
		_: base = [Color("efe4d0"), Color("e6cfa8"), Color("f0d8c8")][rng.randi() % 3]
	return Color(base.r * shade, base.g * shade, base.b * shade)


## Crossed tapered blades; vertex colour darkens the base so tufts read as volume.
func _tuft(blades: int, width: float, height: float, lean: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in blades:
		var angle := float(blade) / blades * TAU + 0.3 * blade
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var side := out.cross(Vector3.UP).normalized() * width
		var h := height * (0.75 + 0.25 * sin(blade * 2.3))
		var tip := out * (h * lean + 0.06) + Vector3.UP * h
		var mid := out * (h * lean * 0.4 + 0.03) + Vector3.UP * h * 0.55
		var dark := Color(0.42, 0.42, 0.42)
		var light := Color(1.0, 1.0, 1.0)
		var normal := (Vector3.UP + out * 0.4).normalized()
		var base_l := -side + Vector3.DOWN * 0.025
		var base_r := side + Vector3.DOWN * 0.025
		_tri(st, [base_l, base_r, mid + side * 0.6], [dark, dark, Color(0.75, 0.75, 0.75)], normal)
		_tri(st, [base_l, mid + side * 0.6, mid - side * 0.6], [dark, Color(0.75, 0.75, 0.75), Color(0.75, 0.75, 0.75)], normal)
		_tri(st, [mid - side * 0.6, mid + side * 0.6, tip], [Color(0.75, 0.75, 0.75), Color(0.75, 0.75, 0.75), light], normal)
	return st.commit()


func _leaf() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	for k in 8:
		var a := float(k) / 8.0 * TAU
		pts.append(Vector3(cos(a) * 0.075, 0.0, sin(a) * 0.04 * (1.0 - 0.3 * cos(a))))
	for k in 8:
		_tri(st, [Vector3(0, 0.004, 0), pts[k], pts[(k + 1) % 8]], [Color(0.85, 0.85, 0.85), Color.WHITE, Color.WHITE], Vector3.UP)
	return st.commit()


func _pebble() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 7
	sphere.rings = 4
	return _colored([[sphere, Transform3D.IDENTITY, Color.WHITE]])


func _twig() -> ArrayMesh:
	var stick := BoxMesh.new()
	stick.size = Vector3(0.6, 0.025, 0.025)
	var branch := BoxMesh.new()
	branch.size = Vector3(0.22, 0.02, 0.02)
	return _colored([
		[stick, Transform3D.IDENTITY, Color.WHITE],
		[branch, Transform3D(Basis(Vector3.UP, 0.6), Vector3(0.12, 0.0, -0.06)), Color(0.9, 0.9, 0.9)],
	])


func _mushroom() -> ArrayMesh:
	var stem := CylinderMesh.new()
	stem.top_radius = 0.018
	stem.bottom_radius = 0.025
	stem.height = 0.09
	stem.radial_segments = 6
	var cap := SphereMesh.new()
	cap.radius = 0.055
	cap.height = 0.06
	cap.is_hemisphere = true
	cap.radial_segments = 8
	cap.rings = 3
	return _colored([
		[stem, Transform3D(Basis.IDENTITY, Vector3(0, 0.045, 0)), Color.WHITE],
		[cap, Transform3D(Basis.IDENTITY, Vector3(0, 0.085, 0)), Color(0.62, 0.36, 0.26)],  # darker cap over a pale stem
	])


func _colored(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts:
		var arrays: Array = (part[0] as Mesh).surface_get_arrays(0)
		var transform: Transform3D = part[1]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for index in indices:
			st.set_color(part[2])
			st.set_normal((transform.basis * normals[index]).normalized())
			st.add_vertex(transform * vertices[index])
	return st.commit()


func _tri(st: SurfaceTool, points: Array, colors: Array, normal: Vector3) -> void:
	for i in 3:
		st.set_color(colors[i])
		st.set_normal(normal)
		st.add_vertex(points[i])
