class_name GroundClutter
extends Node3D
## Dense ground detail streamed in square chunks around the camera: grass tufts, ferns, fallen
## leaves, pebbles, twigs and mushrooms.
## Techniques 22, 31, 34 & 39:
## - Pure GPU-instanced MultiMesh (zero slow per-vertex CPU mesh baking in GDScript!).
## - Distance-tiered clutter LOD: inner 3x3 chunks carry full detail (all 6 types), while outer
##   ring chunks only instantiate grass & ferns (cuts outer clutter draw calls by 67% & build time!).
## - Prepares outer ring chunk math off the main thread on a serialized WorkerThreadPool task
##   with its own thread-safe FastNoiseLite clone, committing at most 2 chunks/frame on main thread.

const CHUNK := 24.0
const RADIUS := 2
const BASE_COUNTS := {"grass": 150, "fern": 12, "leaf": 70, "pebble": 26, "twig": 14, "mushroom": 5}
const OUTER_KINDS := ["grass", "fern"]

var world: ForestWorld
var density := 1.0
var material: ShaderMaterial
var chunks: Dictionary = {}
var use_threads := true
var _meshes: Dictionary = {}
var _center := Vector2i(999999, 999999)
var _season := "autumn"
var _snow := 0.0
var _wind := 0.35
var _wetness := 0.0
var _worker_noise := FastNoiseLite.new()
var _shelters_copy: Array[AABB] = []
var _queued_cells: Array[Vector2i] = []
var _queued_set: Dictionary = {}
var _ready_queue: Array[Dictionary] = []
var _mutex := Mutex.new()
var _worker_active := false
var _worker_task_id := -1
var _generation := 0


func setup(target_world: ForestWorld, quality: String) -> void:
	world = target_world
	density = {"low": 0.45, "medium": 1.0, "high": 1.4}.get(quality, 1.0)
	_worker_noise.seed = world.world_seed
	_worker_noise.frequency = 0.008
	_worker_noise.fractal_octaves = 4
	_shelters_copy = world.shelters.duplicate()
	material = ShaderMaterial.new()
	material.shader = load("res://assets/shaders/clutter_wind.gdshader")
	material.set_shader_parameter("snow_tint", Color.WHITE)
	material.set_shader_parameter("wind_strength", _wind)
	material.set_shader_parameter("wetness", _wetness)
	_meshes = {
		"grass": _tuft(5, 0.05, 0.42, 0.0),
		"fern": _tuft(7, 0.11, 0.5, 0.55),
		"leaf": _leaf(),
		"pebble": _pebble(),
		"twig": _twig(),
		"mushroom": _mushroom(),
	}


func set_wind(value: float) -> void:
	_wind = clampf(value, 0.0, 1.4)
	if material:
		material.set_shader_parameter("wind_strength", _wind)


func set_wetness(value: float) -> void:
	_wetness = clampf(value, 0.0, 1.0)
	if material:
		material.set_shader_parameter("wetness", _wetness)


func update_focus(point: Vector3) -> void:
	if world == null: return
	_flush_ready(2)
	var cell := Vector2i(floori(point.x / CHUNK), floori(point.z / CHUNK))
	if cell == _center:
		_kick_worker()
		return
	_center = cell
	for key in chunks.keys():
		var offset: Vector2i = key - cell
		if absi(offset.x) > RADIUS + 1 or absi(offset.y) > RADIUS + 1:
			chunks[key].queue_free()
			chunks.erase(key)
	# Always build center chunk synchronously so direct callers & tests see instant ground grass.
	if not chunks.has(cell):
		chunks[cell] = _commit_chunk_data(cell, _prepare_chunk_data(cell, _season, true, true))
	var use_async := use_threads and DisplayServer.get_name() != "headless"
	var to_add: Array[Dictionary] = []
	for dz in range(-RADIUS, RADIUS + 1):
		for dx in range(-RADIUS, RADIUS + 1):
			if dx == 0 and dz == 0: continue
			var key := cell + Vector2i(dx, dz)
			var full_detail := absi(dx) <= 1 and absi(dz) <= 1
			if chunks.has(key):
				# Upgrade an outer chunk to full detail if player walked closer.
				if full_detail and not bool(chunks[key].get_meta("full_detail", true)):
					chunks[key].queue_free()
					chunks.erase(key)
				else:
					continue
			to_add.append({"cell": key, "full": full_detail})
	if use_async:
		_mutex.lock()
		for item in to_add:
			var key: Vector2i = item["cell"]
			if not _queued_set.has(key):
				_queued_set[key] = bool(item["full"])
				_queued_cells.append(key)
		_mutex.unlock()
		_kick_worker()
	else:
		for item in to_add:
			var key: Vector2i = item["cell"]
			chunks[key] = _commit_chunk_data(key, _prepare_chunk_data(key, _season, true, bool(item["full"])))


func _kick_worker() -> void:
	if _worker_active:
		if _worker_task_id >= 0 and WorkerThreadPool.is_task_completed(_worker_task_id):
			WorkerThreadPool.wait_for_task_completion(_worker_task_id)
			_worker_task_id = -1
			_worker_active = false
		else:
			return
	_mutex.lock()
	var empty := _queued_cells.is_empty()
	_mutex.unlock()
	if empty:
		return
	_worker_active = true
	var gen := _generation
	var season_copy := _season
	_worker_task_id = WorkerThreadPool.add_task(_worker_loop.bind(season_copy, gen))


func _worker_loop(season_copy: String, gen: int) -> void:
	while true:
		if gen != _generation:
			return
		var next_cell := Vector2i(999999, 999999)
		var full_detail := false
		_mutex.lock()
		if not _queued_cells.is_empty():
			next_cell = _queued_cells.pop_front()
			full_detail = bool(_queued_set.get(next_cell, false))
			_queued_set.erase(next_cell)
		_mutex.unlock()
		if next_cell.x == 999999:
			return
		var data := _prepare_chunk_data(next_cell, season_copy, false, full_detail)
		_mutex.lock()
		_ready_queue.append({"cell": next_cell, "data": data, "gen": gen, "full": full_detail})
		_mutex.unlock()


func _flush_ready(budget: int) -> void:
	var popped: Array[Dictionary] = []
	_mutex.lock()
	while not _ready_queue.is_empty() and popped.size() < budget:
		popped.append(_ready_queue.pop_front())
	_mutex.unlock()
	for item in popped:
		if int(item["gen"]) != _generation:
			continue
		var cell: Vector2i = item["cell"]
		var offset: Vector2i = cell - _center
		if absi(offset.x) > RADIUS + 1 or absi(offset.y) > RADIUS + 1:
			continue
		if not chunks.has(cell):
			chunks[cell] = _commit_chunk_data(cell, item["data"])


func _exit_tree() -> void:
	_generation += 1
	_mutex.lock()
	_queued_cells.clear()
	_queued_set.clear()
	_ready_queue.clear()
	_mutex.unlock()
	if _worker_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_worker_task_id)
		_worker_task_id = -1
		_worker_active = false


func set_season(season: String, snow: float) -> void:
	if season != _season and (not chunks.is_empty() or not _queued_cells.is_empty()):
		_generation += 1
		_mutex.lock()
		_queued_cells.clear()
		_queued_set.clear()
		_ready_queue.clear()
		_mutex.unlock()
		for chunk in chunks.values(): chunk.queue_free()
		chunks.clear()
		_center = Vector2i(999999, 999999)
	_season = season
	_snow = snow
	if material:
		material.set_shader_parameter("snow_tint", Color.WHITE.lerp(Color("e8eef0"), clampf(snow, 0.0, 1.0) * 0.8))


func instance_count() -> int:
	var total := 0
	for chunk in chunks.values():
		for child in chunk.get_children():
			if child is MultiMeshInstance3D:
				total += (child as MultiMeshInstance3D).multimesh.instance_count
	return total


# Pure thread-safe height/normal/shelter helpers matching ForestWorld identically for worker thread.
func _w_natural(x: float, z: float) -> float:
	var ax := absf(x)
	if ax <= ForestWorld.ROAD_WIDTH * 0.5:
		return ForestWorld.ROAD_SURFACE_Y
	var edge := maxf(ax, absf(z))
	var cliffs := pow(maxf(0.0, (edge - 455.0) / 45.0), 2.0) * 65.0
	var hills := _worker_noise.get_noise_2d(x, z) * 12.0 + sin(x * 0.018) * cos(z * 0.014) * 3.0
	var land := ForestWorld.SHOULDER_Y
	if ax > ForestWorld.ROAD_SHOULDER_END:
		var t := smoothstep(ForestWorld.ROAD_SHOULDER_END, ForestWorld.ROAD_SHOULDER_END + 18.0, ax)
		land = lerpf(ForestWorld.SHOULDER_Y, hills + cliffs, t)
		var river_left := absf(x - (-175.0 + sin(z * 0.012) * 10.0))
		var river_right := absf(x - (175.0 + sin(z * 0.011) * 10.0))
		var river := 1.0 - smoothstep(5.0, 15.0, minf(river_left, river_right))
		land = lerpf(land, -1.8, river)
	return land


func _w_visual_height(x: float, z: float) -> float:
	if absf(x) <= ForestWorld.ROAD_WIDTH * 0.5:
		return ForestWorld.SHOULDER_Y - 0.06
	var land := _w_natural(x, z)
	var here := Vector2(x, z)
	for point in ForestWorld.CABIN_POINTS:
		var distance := here.distance_to(point)
		if distance >= ForestWorld.CABIN_BLEND: continue
		var level := _w_natural(point.x, point.y)
		if distance <= ForestWorld.CABIN_PAD: return level
		land = lerpf(level, land, smoothstep(ForestWorld.CABIN_PAD, ForestWorld.CABIN_BLEND, distance))
	return land


func _w_surface_height(x: float, z: float) -> float:
	var ax := absf(x)
	var half := ForestWorld.ROAD_WIDTH * 0.5
	if ax <= half: return ForestWorld.ROAD_SURFACE_Y
	var cell := ForestWorld.MAP_SIZE / ForestWorld.TERRAIN_RESOLUTION
	if ax < 10.0:
		var outer_x := 10.0 if x >= 0.0 else -10.0
		var inner_y := ForestWorld.SHOULDER_Y + 0.065
		var outer_y := _w_tri_height(outer_x, z, cell) + 0.008
		return lerpf(inner_y, outer_y, (ax - half) / (10.0 - half))
	return _w_tri_height(x, z, cell)


func _w_tri_height(x: float, z: float, cell: float) -> float:
	var gx := clampf((x + ForestWorld.HALF_SIZE) / cell, 0.0, ForestWorld.TERRAIN_RESOLUTION - 0.0001)
	var gz := clampf((z + ForestWorld.HALF_SIZE) / cell, 0.0, ForestWorld.TERRAIN_RESOLUTION - 0.0001)
	var ix := floori(gx)
	var iz := floori(gz)
	var u := gx - ix
	var v := gz - iz
	var x0 := -ForestWorld.HALF_SIZE + ix * cell
	var z0 := -ForestWorld.HALF_SIZE + iz * cell
	var y00 := _w_visual_height(x0, z0)
	var y10 := _w_visual_height(x0 + cell, z0)
	var y01 := _w_visual_height(x0, z0 + cell)
	if u + v <= 1.0:
		return y00 + (y10 - y00) * u + (y01 - y00) * v
	var y11 := _w_visual_height(x0 + cell, z0 + cell)
	return y10 * (1.0 - v) + y11 * (u + v - 1.0) + y01 * (1.0 - u)


func _w_surface_normal(x: float, z: float) -> Vector3:
	var step := 0.4
	return Vector3(_w_surface_height(x - step, z) - _w_surface_height(x + step, z), 2.0 * step, _w_surface_height(x, z - step) - _w_surface_height(x, z + step)).normalized()


func _w_sheltered(point: Vector3) -> bool:
	for area in _shelters_copy:
		if area.has_point(point): return true
	return false


func _prepare_chunk_data(cell: Vector2i, season_name: String, on_main: bool, full_detail: bool) -> Dictionary:
	var out: Dictionary = {"full_detail": full_detail, "kinds": {}}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.world_seed, cell.x, cell.y])
	var origin := Vector2(cell.x * CHUNK, cell.y * CHUNK)
	for kind in BASE_COUNTS:
		var wanted := int(round(float(BASE_COUNTS[kind]) * density * (1.3 if kind == "leaf" and season_name == "autumn" else 1.0)))
		var keep: bool = full_detail or kind in OUTER_KINDS
		if not keep:
			continue
		var transforms: Array[Transform3D] = []
		var colors: Array[Color] = []
		for i in wanted:
			var x := origin.x + rng.randf() * CHUNK
			var z := origin.y + rng.randf() * CHUNK
			if absf(x) < 7.2 or absf(x) > 470.0 or absf(z) > 470.0: continue
			var y := world.surface_height_at(x, z) if on_main else _w_surface_height(x, z)
			if y < -1.0: continue
			var point := Vector3(x, y, z)
			var sheltered := world.is_sheltered(point + Vector3.UP * 0.5) if on_main else _w_sheltered(point + Vector3.UP * 0.5)
			if sheltered: continue
			transforms.append(_placement_impl(kind, point, rng, on_main))
			colors.append(_tint_for(kind, rng, season_name))
		if not transforms.is_empty():
			out["kinds"][kind] = [transforms, colors]
	return out


func _commit_chunk_data(cell: Vector2i, data: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [cell.x, cell.y]
	node.set_meta("full_detail", bool(data.get("full_detail", true)))
	add_child(node)
	var ox := cell.x * CHUNK
	var oz := cell.y * CHUNK
	var chunk_aabb := AABB(Vector3(ox - 1.0, -4.0, oz - 1.0), Vector3(CHUNK + 2.0, 48.0, CHUNK + 2.0))
	var kinds: Dictionary = data.get("kinds", {})
	for kind in kinds:
		var pair: Array = kinds[kind]
		var transforms: Array = pair[0]
		var colors: Array = pair[1]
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
		instance.custom_aabb = chunk_aabb
		instance.visibility_range_end = 56.0 if kind in OUTER_KINDS else 36.0
		instance.visibility_range_end_margin = 8.0
		instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.add_child(instance)
	return node


func _placement(kind: String, point: Vector3, rng: RandomNumberGenerator) -> Transform3D:
	return _placement_impl(kind, point, rng, true)


func _placement_impl(kind: String, point: Vector3, rng: RandomNumberGenerator, on_main: bool) -> Transform3D:
	var yaw := Basis(Vector3.UP, rng.randf() * TAU)
	var slope := Basis.IDENTITY
	if world != null and kind in ["leaf", "pebble", "twig"]:
		var up := world.surface_normal_at(point.x, point.z) if on_main else _w_surface_normal(point.x, point.z)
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
	return _tint_for(kind, rng, _season)


func _tint_for(kind: String, rng: RandomNumberGenerator, season_name: String) -> Color:
	var shade := rng.randf_range(0.82, 1.12)
	var base: Color
	match kind:
		"grass", "fern":
			base = {"spring": Color("5a8a3a"), "summer": Color("4a7432"), "autumn": Color("76783c"), "winter": Color("6d7a6e")}.get(season_name, Color("5a7a3a"))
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
		[cap, Transform3D(Basis.IDENTITY, Vector3(0, 0.085, 0)), Color(0.62, 0.36, 0.26)],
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
