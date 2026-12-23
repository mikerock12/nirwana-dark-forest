class_name ForestWorld
extends Node3D

const MAP_SIZE := 1000.0
const HALF_SIZE := MAP_SIZE * 0.5
const ROAD_WIDTH := 12.0
const CELL_SIZE := 200.0
const TERRAIN_RESOLUTION := 100
## Driving surface. Collision stays on this constant height for the whole road.
const ROAD_SURFACE_Y := 0.0
## Flat shoulder just outside the asphalt, a low curb below the driving surface.
const SHOULDER_Y := -0.22
const ROAD_SHOULDER_END := 14.0
## Collision samples inside this |x| are forced to SHOULDER_Y so a coarse terrain
## triangle cannot slope through the driving slab.
const ROAD_COLLISION_FLAT := 10.0
## Cabin pad is wider than the building plus one terrain cell, so every triangle
## under the floor and the door is exactly the height at the cabin center.
const CABIN_PAD := 22.0
const CABIN_BLEND := 40.0
const CABIN_POINTS := [Vector2(-32, -22), Vector2(48, -45), Vector2(-55, 55), Vector2(-75, -90), Vector2(95, 130), Vector2(-110, 210), Vector2(120, -220), Vector2(-250, -130), Vector2(260, 180)]

var world_seed := 0
var noise := FastNoiseLite.new()
var ground_material: StandardMaterial3D
var tree_material: StandardMaterial3D
var grass_material: StandardMaterial3D
var clutter: GroundClutter
var shelters: Array[AABB] = []
var fire_positions: Array[Vector3] = []
var fire_lights: Array[OmniLight3D] = []
var tree_obstacles: Array[Vector3] = []
var safe_spawn := Vector3(-25, 0, 10)
## World-space samples of each cabin door, filled by _cabin. outside/inside are capsule centers.
var cabin_entries: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _road_visual: Node3D
var _wood: StandardMaterial3D
var _roof: StandardMaterial3D
var _stone: StandardMaterial3D
var _road: StandardMaterial3D
var _road_surface_material: StandardMaterial3D
var _snow_cover := 0.0
var _season := "autumn"
var _daylight := 1.0


func build(seed_value: int, quality: String = "medium") -> void:
	world_seed = seed_value
	_rng.seed = seed_value
	noise.seed = seed_value
	noise.frequency = 0.008
	noise.fractal_octaves = 4
	_wood = MeshTools.material(Color("513b29"), 0.88)
	_roof = MeshTools.material(Color("27302d"), 0.92)
	_stone = MeshTools.material(Color("59615c"), 0.96)
	_road = MeshTools.textured(load("res://assets/textures/asphalt.png"), Color.WHITE)
	_road.roughness = 0.88
	_road.normal_enabled = true
	_road.normal_texture = load("res://assets/textures/asphalt_normal.png")
	_road.normal_scale = 0.65
	_road.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_build_terrain()
	_build_road()
	_build_water()
	_build_vegetation()
	_build_road_shoulders()
	_build_undergrowth()
	_build_cabins()
	_build_ruins()
	clutter = GroundClutter.new()
	clutter.name = "GroundClutter"
	add_child(clutter)
	clutter.setup(self, quality)
	clutter.set_season(_season, _snow_cover)
	safe_spawn.y = surface_height_at(safe_spawn.x, safe_spawn.z) + 0.05


## Walkable height: the road slab, the flat shoulder, hills, rivers and cabin pads.
func height_at(x: float, z: float) -> float:
	return _with_cabins(x, z, _natural(x, z))


func _natural(x: float, z: float) -> float:
	var ax := absf(x)
	if ax <= ROAD_WIDTH * 0.5:
		return ROAD_SURFACE_Y
	var edge := maxf(ax, absf(z))
	var cliffs := pow(maxf(0.0, (edge - 455.0) / 45.0), 2.0) * 65.0
	var hills := noise.get_noise_2d(x, z) * 12.0 + sin(x * 0.018) * cos(z * 0.014) * 3.0
	var land := SHOULDER_Y
	if ax > ROAD_SHOULDER_END:
		var t := smoothstep(ROAD_SHOULDER_END, ROAD_SHOULDER_END + 18.0, ax)
		land = lerpf(SHOULDER_Y, hills + cliffs, t)
		var river_left := absf(x - (-175.0 + sin(z * 0.012) * 10.0))
		var river_right := absf(x - (175.0 + sin(z * 0.011) * 10.0))
		var river := 1.0 - smoothstep(5.0, 15.0, minf(river_left, river_right))
		land = lerpf(land, -1.8, river)
	return land


func _with_cabins(x: float, z: float, land: float) -> float:
	var here := Vector2(x, z)
	for point in CABIN_POINTS:
		var distance := here.distance_to(point)
		if distance >= CABIN_BLEND:
			continue
		var level := _natural(point.x, point.y)
		if distance <= CABIN_PAD:
			return level
		land = lerpf(level, land, smoothstep(CABIN_PAD, CABIN_BLEND, distance))
	return land


## Terrain collision under the road stays on the shoulder plane. The driving slab is a separate box.
func collision_height(x: float, z: float) -> float:
	if absf(x) <= ROAD_COLLISION_FLAT:
		return SHOULDER_Y
	return height_at(x, z)


## Visual ground under the asphalt is tucked below the slab so it cannot show through.
func visual_height(x: float, z: float) -> float:
	if absf(x) <= ROAD_WIDTH * 0.5:
		return SHOULDER_Y - 0.06
	return height_at(x, z)


## Exact height of the rendered terrain triangle, including its 10 m rasterization.
func _terrain_triangle_height(x: float, z: float) -> float:
	var cell := MAP_SIZE / TERRAIN_RESOLUTION
	var gx := clampf((x + HALF_SIZE) / cell, 0.0, TERRAIN_RESOLUTION - 0.0001)
	var gz := clampf((z + HALF_SIZE) / cell, 0.0, TERRAIN_RESOLUTION - 0.0001)
	var ix := floori(gx)
	var iz := floori(gz)
	var u := gx - ix
	var v := gz - iz
	var x0 := -HALF_SIZE + ix * cell
	var z0 := -HALF_SIZE + iz * cell
	var y00 := visual_height(x0, z0)
	var y10 := visual_height(x0 + cell, z0)
	var y01 := visual_height(x0, z0 + cell)
	if u + v <= 1.0:
		return y00 + (y10 - y00) * u + (y01 - y00) * v
	var y11 := visual_height(x0 + cell, z0 + cell)
	return y10 * (1.0 - v) + y11 * (u + v - 1.0) + y01 * (1.0 - u)


## Exact height of the visible ground everywhere: road slab, sloped shoulder, and terrain mesh.
func surface_height_at(x: float, z: float) -> float:
	var ax := absf(x)
	var half := ROAD_WIDTH * 0.5
	if ax <= half:
		return ROAD_SURFACE_Y
	if ax < 10.0:
		var outer_x := 10.0 if x >= 0.0 else -10.0
		var inner_y := SHOULDER_Y + 0.065
		var outer_y := _terrain_triangle_height(outer_x, z) + 0.008
		var t := (ax - half) / (10.0 - half)
		return lerpf(inner_y, outer_y, t)
	return _terrain_triangle_height(x, z)


## Unit surface normal of the rendered ground at (x, z), for aligning props and ground rings to slopes.
func surface_normal_at(x: float, z: float) -> Vector3:
	var step := 0.4
	var hl := surface_height_at(x - step, z)
	var hr := surface_height_at(x + step, z)
	var hb := surface_height_at(x, z - step)
	var hf := surface_height_at(x, z + step)
	return Vector3(hl - hr, 2.0 * step, hb - hf).normalized()


## Minimum rendered ground height across a circular footprint so wide objects never float on slopes.
func footprint_min_height(x: float, z: float, radius: float) -> float:
	var low := surface_height_at(x, z)
	if radius <= 0.05:
		return low
	for i in 8:
		var a := float(i) * TAU / 8.0
		low = minf(low, surface_height_at(x + cos(a) * radius, z + sin(a) * radius))
	return low


func is_road(point: Vector3) -> bool:
	return absf(point.x) < ROAD_WIDTH * 0.5


func is_sheltered(point: Vector3) -> bool:
	for area in shelters:
		if area.has_point(point):
			return true
	return false


func near_fire(point: Vector3) -> bool:
	for fire in fire_positions:
		if point.distance_squared_to(fire) < 9.0:
			return true
	return false


func player_spawn_position(index: int) -> Vector3:
	var offsets := [
		Vector2(0.0, 0.0),
		Vector2(2.2, 1.5),
		Vector2(-2.2, 1.5),
		Vector2(2.2, -1.5),
		Vector2(-2.2, -1.5),
		Vector2(0.0, 2.6),
	]
	var preferred: Vector2 = offsets[index % offsets.size()]
	var base := Vector2(safe_spawn.x, safe_spawn.z)
	for attempt in offsets.size():
		var off: Vector2 = preferred if attempt == 0 else offsets[(index + attempt) % offsets.size()]
		var candidate := base + off
		if absf(candidate.x) < 15.0: continue
		var ground_y := surface_height_at(candidate.x, candidate.y)
		var point := Vector3(candidate.x, ground_y + 0.12, candidate.y)
		if is_sheltered(point) or _near_tree(candidate.x, candidate.y, 1.2): continue
		return point
	return Vector3(safe_spawn.x, surface_height_at(safe_spawn.x, safe_spawn.z) + 0.12, safe_spawn.z)


func _near_tree(x: float, z: float, margin: float) -> bool:
	for tree in tree_obstacles:
		var dx := x - tree.x
		var dz := z - tree.z
		var min_dist := tree.y + margin
		if dx * dx + dz * dz < min_dist * min_dist:
			return true
	return false


func safe_position(near: Vector3, minimum: float = 12.0, maximum: float = 30.0) -> Vector3:
	for attempt in 48:
		var angle := _rng.randf() * TAU
		var distance := _rng.randf_range(minimum, maximum)
		var p := near + Vector3(cos(angle) * distance, 0, sin(angle) * distance)
		p.x = clampf(p.x, -440, 440)
		p.z = clampf(p.z, -440, 440)
		if absf(p.x) < 18 or is_sheltered(p) or _near_tree(p.x, p.z, 1.15):
			continue
		var ground_y := surface_height_at(p.x, p.z)
		if ground_y < -1.0:
			continue
		p.y = ground_y
		return p
	return player_spawn_position(0)


func _build_terrain() -> void:
	var visual := _terrain_mesh(false)
	var collision_mesh := _terrain_mesh(true)
	ground_material = MeshTools.textured(load("res://assets/textures/forest_floor.png"), Color("b4a47e"))
	ground_material.uv1_scale = Vector3(220, 220, 1)  # one tile every ~4.5 m
	ground_material.roughness = 0.94
	ground_material.vertex_color_use_as_albedo = true
	ground_material.normal_enabled = true
	ground_material.normal_texture = load("res://assets/textures/forest_floor_normal.png")
	ground_material.normal_scale = 0.9
	ground_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var ground := MeshTools.mesh_node(self, visual, ground_material)
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var trimesh := collision_mesh.create_trimesh_shape()
	if trimesh is ConcavePolygonShape3D:
		(trimesh as ConcavePolygonShape3D).backface_collision = true
	collision.shape = trimesh
	body.add_child(collision)
	ground.add_child(body)


func _terrain_mesh(for_collision: bool) -> ArrayMesh:
	var resolution := TERRAIN_RESOLUTION
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var patches := FastNoiseLite.new()
	patches.seed = world_seed + 17
	patches.frequency = 0.03
	for z in resolution + 1:
		for x in resolution + 1:
			var wx := -HALF_SIZE + float(x) / resolution * MAP_SIZE
			var wz := -HALF_SIZE + float(z) / resolution * MAP_SIZE
			var wy := collision_height(wx, wz) if for_collision else visual_height(wx, wz)
			vertices.append(Vector3(wx, wy, wz))
			var n := patches.get_noise_2d(wx, wz)
			var m := noise.get_noise_2d(wz * 1.7, wx * 1.7)
			var patch := Color(1.0, 1.0, 1.0)
			if n > 0.15: patch = patch.lerp(Color(0.82, 1.08, 0.78), clampf((n - 0.15) * 3.0, 0.0, 1.0))
			elif n < -0.2: patch = patch.lerp(Color(1.1, 0.95, 0.8), clampf((-n - 0.2) * 3.0, 0.0, 1.0))
			colors.append(patch * (0.92 + m * 0.16))
			normals.append(Vector3.UP)
			uvs.append(Vector2(float(x) / resolution, float(z) / resolution))
	for z in resolution:
		for x in resolution:
			var a := z * (resolution + 1) + x
			var b := a + 1
			var c := a + resolution + 1
			var d := c + 1
			indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.regen_normal_maps()
	return mesh


func _build_road() -> void:
	_build_road_collision()
	_road_visual = Node3D.new()
	_road_visual.name = "RoadVisual"
	add_child(_road_visual)
	_build_road_meshes()
	var line_mat := MeshTools.material(Color("d4bd68"), 0.65)
	var white := MeshTools.material(Color("c9c9b9"), 0.65)
	for z in range(-495, 500, 10):
		MeshTools.box(_road_visual, Vector3(0.12, 0.012, 4.6), Vector3(0, ROAD_SURFACE_Y + 0.008, z), line_mat)
	for side in [-1.0, 1.0]:
		MeshTools.box(_road_visual, Vector3(0.12, 0.012, MAP_SIZE), Vector3(side * 5.65, ROAD_SURFACE_Y + 0.008, 0), white)
	for z in [-300.0, -100.0, 120.0, 310.0]:
		for side in [-1.0, 1.0]:
			var x: float = side * 9.2
			var y := surface_height_at(x, z) - 0.1
			MeshTools.cylinder(self, 0.10, 4.5, Vector3(x, y + 2.25, z), _wood, 8)
			MeshTools.box(self, Vector3(2.4, 0.8, 0.12), Vector3(x, y + 4.0, z), _wood)


## One box. Its top is ROAD_SURFACE_Y everywhere, so vehicles and players never follow visual bumps.
func _build_road_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "RoadCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	var thickness := ROAD_SURFACE_Y - (SHOULDER_Y + 0.06)
	var shape := BoxShape3D.new()
	shape.size = Vector3(ROAD_WIDTH, thickness, MAP_SIZE)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0, ROAD_SURFACE_Y - thickness * 0.5, 0)
	body.add_child(collision)
	add_child(body)


## Continuous flat asphalt, curb faces and compacted shoulders. Wear lives in the texture,
## so the visible road and the collision slab describe the same physical surface.
func _build_road_meshes() -> void:
	var y := ROAD_SURFACE_Y
	var half := ROAD_WIDTH * 0.5
	var asphalt := _surface_builder()
	asphalt.quad(Vector3(-half, y, -HALF_SIZE), Vector3(half, y, -HALF_SIZE), Vector3(half, y, HALF_SIZE), Vector3(-half, y, HALF_SIZE))
	asphalt.quad(Vector3(-half, SHOULDER_Y + 0.06, -HALF_SIZE), Vector3(-half, y, -HALF_SIZE), Vector3(-half, y, HALF_SIZE), Vector3(-half, SHOULDER_Y + 0.06, HALF_SIZE))
	asphalt.quad(Vector3(half, y, -HALF_SIZE), Vector3(half, SHOULDER_Y + 0.06, -HALF_SIZE), Vector3(half, SHOULDER_Y + 0.06, HALF_SIZE), Vector3(half, y, HALF_SIZE))
	_commit_surface(_road_visual, asphalt, _road, "Asphalt")
	_road_surface_material = (_road_visual.get_node("Asphalt") as MeshInstance3D).material_override as StandardMaterial3D
	var shoulder := _surface_builder()
	var z := -HALF_SIZE
	while z < HALF_SIZE - 0.1:
		var z2 := minf(z + 10.0, HALF_SIZE)
		for side in [-1.0, 1.0]:
			var inner: float = float(side) * half
			var outer: float = float(side) * 10.0
			var inner_y := SHOULDER_Y + 0.065
			var a := Vector3(inner, inner_y, z)
			var b := Vector3(outer, _terrain_triangle_height(outer, z) + 0.008, z)
			var c := Vector3(outer, _terrain_triangle_height(outer, z2) + 0.008, z2)
			var d := Vector3(inner, inner_y, z2)
			if side > 0.0:
				shoulder.quad(a, b, c, d)
			else:
				shoulder.quad(b, a, d, c)
		z = z2
	var dirt := MeshTools.material(Color("55574a"), 0.96)
	_commit_surface(_road_visual, shoulder, dirt, "ShoulderVisual")
	_build_shoulder_collision(shoulder)


func _build_road_shoulders() -> void:
	if _road_visual == null or tree_material == null:
		return
	var rock_scene: Node3D = load("res://assets/models/kenney/rocks.glb").instantiate()
	var rock_mesh := MeshTools.first_mesh(rock_scene).mesh
	rock_scene.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed ^ 0x51a0
	var rocks: Array[Transform3D] = []
	for i in 90:
		var side := 1.0 if rng.randf() > 0.5 else -1.0
		var x := side * rng.randf_range(8.4, 12.6)
		var z := rng.randf_range(-470.0, 470.0)
		if _near_reserved(x, z):
			continue
		var scale_value := rng.randf_range(0.45, 1.35)
		var rock_y := footprint_min_height(x, z, 0.35 * scale_value) - 0.04 * scale_value
		rocks.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_value), Vector3(x, rock_y, z)))
	_multimesh(rock_mesh, rocks, tree_material, 140.0, _road_visual)
	var tuft := _grass_blade_mesh()
	var tufts: Array[Transform3D] = []
	var grass := MeshTools.material(Color("4d5c38"), 0.98)
	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 240:
		var side := 1.0 if i % 2 == 0 else -1.0
		var x := side * rng.randf_range(6.4, 11.5)
		var z := rng.randf_range(-470.0, 470.0)
		var scale_value := rng.randf_range(0.7, 1.5)
		tufts.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_value), Vector3(x, surface_height_at(x, z), z)))
	_multimesh(tuft, tufts, grass, 90.0, _road_visual)


func _surface_builder() -> SurfaceBuilder:
	return SurfaceBuilder.new()


## The shoulder mesh sits above the flat terrain band. Without its own collider the feet walk through it.
func _build_shoulder_collision(builder: SurfaceBuilder) -> void:
	if builder.vertices.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "ShoulderCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var trimesh := builder.to_mesh().create_trimesh_shape()
	if trimesh is ConcavePolygonShape3D:
		(trimesh as ConcavePolygonShape3D).backface_collision = true
	collision.shape = trimesh
	body.add_child(collision)
	add_child(body)


func _commit_surface(parent: Node3D, builder: SurfaceBuilder, material: Material, node_name: String) -> void:
	if builder.vertices.is_empty():
		return
	var mat := material.duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshTools.mesh_node(parent, builder.to_mesh(), mat)
	node.name = node_name


func _grass_blade_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for blade in 2:
		var right := Vector3(cos(blade * PI * 0.5), 0, sin(blade * PI * 0.5)) * 0.18
		var base := vertices.size()
		vertices.append_array(PackedVector3Array([-right, right, right * 0.15 + Vector3.UP * 0.42, -right * 0.15 + Vector3.UP * 0.42]))
		for i in 4:
			normals.append(Vector3.UP)
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


class SurfaceBuilder extends RefCounted:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
		var n := (p1 - p0).cross(p3 - p0)
		if n.y < 0.0:
			var swap := p1
			p1 = p3
			p3 = swap
		var base := vertices.size()
		vertices.append_array(PackedVector3Array([p0, p1, p2, p3]))
		for point in [p0, p1, p2, p3]:
			normals.append(Vector3.UP)
			uvs.append(Vector2(point.x * 0.1, point.z * 0.1))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

	func to_mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


func _build_water() -> void:
	var water := MeshTools.material(Color(0.08, 0.22, 0.25, 0.78), 0.18, 0.1)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for side in [-1.0, 1.0]:
		MeshTools.box(self, Vector3(17, 0.08, MAP_SIZE), Vector3(side * 175, -1.05, 0), water)
		for z in [-180.0, 60.0, 280.0]:
			for plank in 16:
				MeshTools.box(self, Vector3(1.25, 0.16, 3.0), Vector3(side * 175 - 10 + plank * 1.3, 0.4, z), _wood, true)


func _build_vegetation() -> void:
	tree_material = MeshTools.textured(load("res://assets/models/kenney/Textures/colormap.png"))
	var pine_scene: Node3D = load("res://assets/models/kenney/pine.glb").instantiate()
	var crooked_scene: Node3D = load("res://assets/models/kenney/pine-crooked.glb").instantiate()
	var rock_scene: Node3D = load("res://assets/models/kenney/rocks.glb").instantiate()
	var pine_mesh := MeshTools.first_mesh(pine_scene).mesh
	var crooked_mesh := MeshTools.first_mesh(crooked_scene).mesh
	var rock_mesh := MeshTools.first_mesh(rock_scene).mesh
	pine_scene.free()
	crooked_scene.free()
	rock_scene.free()
	var cells: Dictionary = {}
	var rocks: Array[Transform3D] = []
	tree_obstacles.clear()
	for i in 3200:
		var x := _rng.randf_range(-465, 465)
		var z := _rng.randf_range(-465, 465)
		if absf(x) < 16 or Vector2(x + 25, z - 10).length() < 16:
			continue
		if _near_reserved(x, z):
			continue
		var kind := i % 4
		var scale_value := _rng.randf_range(2.3, 4.4)
		var tree_y := footprint_min_height(x, z, 0.32 * scale_value)
		var transform := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale_value), Vector3(x, tree_y, z))
		var cell := Vector2i(floori(x / CELL_SIZE), floori(z / CELL_SIZE))
		if not cells.has(cell): cells[cell] = [[], []]
		cells[cell][0 if kind != 0 else 1].append(transform)
		var body := StaticBody3D.new()
		body.position = Vector3(x, tree_y + 1.5, z)
		body.collision_layer = 1
		body.collision_mask = 0
		var collision := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.26 * scale_value
		shape.height = 3.0
		collision.shape = shape
		body.add_child(collision)
		add_child(body)
		tree_obstacles.append(Vector3(x, shape.radius, z))
	for i in 180:
		var x := _rng.randf_range(-460, 460)
		var z := _rng.randf_range(-460, 460)
		if absf(x) < 12: continue
		var rock_scale := _rng.randf_range(1.5, 3.8)
		var rock_y := footprint_min_height(x, z, 0.42 * rock_scale) - 0.05 * rock_scale
		rocks.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * rock_scale), Vector3(x, rock_y, z)))
	for cell in cells:
		for kind in 2:
			var transforms: Array = cells[cell][kind]
			if transforms.is_empty(): continue
			_multimesh(crooked_mesh if kind == 1 else pine_mesh, transforms, tree_material, 230.0)
	_multimesh(rock_mesh, rocks, tree_material, 180.0)


func _multimesh(mesh: Mesh, transforms: Array, material: Material, visibility: float, parent: Node = null) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size(): mm.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.material_override = material
	instance.visibility_range_end = visibility
	instance.visibility_range_end_margin = 25.0
	instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	(parent if parent else self).add_child(instance)


func _build_undergrowth() -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for blade in 3:
		var angle := blade * PI / 3.0
		var right := Vector3(cos(angle), 0, sin(angle)) * 0.24
		var base := vertices.size()
		vertices.append_array(PackedVector3Array([-right, right, right * 0.2 + Vector3.UP * 0.65, -right * 0.2 + Vector3.UP * 0.65]))
		for i in 4: normals.append(Vector3.UP)
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	grass_material = MeshTools.material(Color("52663a"), 0.98)
	grass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var transforms: Array[Transform3D] = []
	for i in 4200:
		var x := _rng.randf_range(-450, 450)
		var z := _rng.randf_range(-450, 450)
		if absf(x) < 10: continue
		var scale_value := _rng.randf_range(0.55, 1.5)
		transforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale_value), Vector3(x, surface_height_at(x, z), z)))
	_multimesh(mesh, transforms, grass_material, 95.0)


func _near_reserved(x: float, z: float) -> bool:
	for p in [Vector2(-32, -22), Vector2(48, -45), Vector2(-55, 55), Vector2(-75, -90), Vector2(95, 130), Vector2(-110, 210), Vector2(120, -220), Vector2(-250, -130), Vector2(260, 180), Vector2(70, -80)]:
		if Vector2(x, z).distance_to(p) < 10: return true
	return false


func _build_cabins() -> void:
	var positions := CABIN_POINTS
	for i in positions.size():
		_cabin(positions[i], i)
	var camp := Vector3(-20, 0, -4)
	camp.y = surface_height_at(camp.x, camp.z)
	fire_positions.append(camp)
	_campfire(camp)


func _cabin(at: Vector2, variant: int) -> void:
	var level := height_at(at.x, at.y)
	var root := Node3D.new()
	root.position = Vector3(at.x, level, at.y)
	root.rotation.y = (variant % 4) * PI * 0.5
	add_child(root)
	# Planks sit on the leveled pad. They are visual only: the pad itself is the floor,
	# so the boards cannot form a lip or bury the doorway.
	MeshTools.box(root, Vector3(7.2, 0.06, 6.2), Vector3(0, 0.0, -0.05), _wood, false)
	MeshTools.box(root, Vector3(3.3, 0.06, 1.6), Vector3(0, 0.0, 4.15), _wood, false)
	MeshTools.box(root, Vector3(7.2, 2.85, 0.22), Vector3(0, 1.42, -3.15), _wood, true)
	for side in [-1.0, 1.0]:
		MeshTools.box(root, Vector3(0.22, 2.85, 6.2), Vector3(side * 3.55, 1.42, -0.05), _wood, true)
	# Front wall split around a 3.4 m door. The lintel stays above a standing survivor.
	MeshTools.box(root, Vector3(1.9, 2.85, 0.22), Vector3(-2.65, 1.42, 3.2), _wood, true)
	MeshTools.box(root, Vector3(1.9, 2.85, 0.22), Vector3(2.65, 1.42, 3.2), _wood, true)
	MeshTools.box(root, Vector3(3.4, 0.42, 0.22), Vector3(0, 2.64, 3.2), _wood, true)
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(8.2, 2.0, 7.2)
	MeshTools.mesh_node(root, roof_mesh, _roof, Vector3(0, 3.55, 0))
	for x in [-3.25, 3.25]:
		for z in [-2.8, 2.8]:
			MeshTools.box(root, Vector3(0.18, 3.0, 0.18), Vector3(x, 1.65, z), _stone)
	var table := MeshTools.box(root, Vector3(1.8, 0.12, 0.9), Vector3(2.45, 0.95, -2.5), _wood, true)
	MeshTools.box(root, Vector3(0.15, 0.9, 0.15), Vector3(2.45, 0.45, -2.5), _wood, true)
	var world_center := root.global_position
	shelters.append(AABB(world_center - Vector3(3.3, 0, 2.8), Vector3(6.6, 3.2, 5.6)))
	cabin_entries.append({
		"level": level,
		"outside": root.global_transform * Vector3(0, 0.95, 5.6),
		"inside": root.global_transform * Vector3(0, 0.95, 1.0),
	})
	var fire := root.global_position + root.basis * Vector3(-1.4, 0.03, -1.1)
	fire_positions.append(fire)
	_campfire(fire)


func _campfire(pos: Vector3) -> void:
	var basket := load("res://assets/models/kenney/fire-basket.glb").instantiate() as Node3D
	add_child(basket)
	basket.position = pos
	basket.scale = Vector3.ONE * 2.0
	_apply_kenney(basket)
	fire_lights.append(Vfx.campfire(self, pos + Vector3.UP * 0.15))


func _build_ruins() -> void:
	var crypt := load("res://assets/models/kenney/crypt.glb").instantiate() as Node3D
	add_child(crypt)
	crypt.position = Vector3(70, footprint_min_height(70.0, -80.0, 4.2) - 0.12, -80)
	crypt.scale = Vector3.ONE * 7.0
	_apply_kenney(crypt)


func _apply_kenney(node: Node) -> void:
	if node is MeshInstance3D:
		node.material_override = tree_material
	for child in node.get_children():
		_apply_kenney(child)


func set_season(season: String, snow: float = 0.0) -> void:
	_season = season
	_snow_cover = snow
	_update_ground()
	if clutter: clutter.set_season(season, snow)
	if tree_material:
		tree_material.albedo_color = {"spring": Color("c4e5b0"), "summer": Color("a2c48d"), "autumn": Color("e5b27c"), "winter": Color("a8b5b5")}.get(season, Color.WHITE)
	if grass_material:
		grass_material.albedo_color = {"spring": Color("64804a"), "summer": Color("4c6837"), "autumn": Color("807044"), "winter": Color("87918a")}.get(season, Color("52663a"))


func set_weather(wetness: float, snow: float) -> void:
	_snow_cover = snow
	if ground_material:
		ground_material.roughness = lerpf(0.94, 0.32, wetness)
	if _road_surface_material:
		_road_surface_material.roughness = lerpf(0.88, 0.28, wetness)
	if clutter and absf(clutter._snow - snow) > 0.05: clutter.set_season(_season, snow)
	_update_ground()


func _update_ground() -> void:
	if not ground_material: return
	# Light-touch seasonal tint over the texture; the sun/moon lighting already handles day and night.
	var tint: Color = {"spring": Color("d8e6c8"), "summer": Color("dce2c4"), "autumn": Color("e6dcc4"), "winter": Color("d8dedc")}.get(_season, Color("e6dcc4"))
	# Snow brightens the soil far past 1.0 so the litter reads as a white blanket with texture under it.
	ground_material.albedo_color = tint.lerp(Color(2.25, 2.3, 2.4), _snow_cover * 0.9)


## Campfire lights breathe with a cheap two-sine flicker.
func flicker_fires(time: float) -> void:
	for i in fire_lights.size():
		var light := fire_lights[i]
		if is_instance_valid(light):
			light.light_energy = 2.1 + sin(time * 13.0 + i * 1.7) * 0.25 + sin(time * 23.0 + i) * 0.18


func set_daylight(value: float) -> void:
	_daylight = clampf(value, 0.0, 1.0)
	_update_ground()
