class_name ForestWorld
extends Node3D

const MAP_SIZE := 1000.0
const HALF_SIZE := MAP_SIZE * 0.5
const ROAD_WIDTH := 12.0
## Spatial vegetation cell size (halved from 200 m to 100 m for tighter frustum culling and LOD).
const CELL_SIZE := 100.0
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
var quality_profile := "medium"
var tree_cell_size := CELL_SIZE
var noise := FastNoiseLite.new()
var ground_material: Material
var ground_shader_material: ShaderMaterial
var tree_material: Material
var tree_shader_material: ShaderMaterial
var impostor_material: ShaderMaterial
var grass_material: ShaderMaterial
var water_material: ShaderMaterial
var clutter: GroundClutter
var shelters: Array[AABB] = []
var fire_positions: Array[Vector3] = []
var fire_lights: Array[OmniLight3D] = []
var fire_entries: Array[Dictionary] = []
var tree_obstacles: Array[Vector3] = []
var safe_spawn := Vector3(-25, 0, 10)
## World-space samples of each cabin door, filled by _cabin. outside/inside are capsule centers.
var cabin_entries: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _road_visual: Node3D
var _wood: StandardMaterial3D
var _roof: StandardMaterial3D
var _stone: StandardMaterial3D
var _kenney_prop_mat: StandardMaterial3D
var _road: StandardMaterial3D
var _road_surface_material: StandardMaterial3D
var _impostor_nodes: Array[MultiMeshInstance3D] = []
var _tree_nodes: Array[MultiMeshInstance3D] = []
var _occluder_nodes: Array[OccluderInstance3D] = []
var _snow_cover := 0.0
var _wetness := 0.0
var _wind := 0.35
var _season := "autumn"
var _daylight := 1.0
var _foliage_wind_enabled := true
var _impostors_enabled := true
var _procedural_noise_enabled := true
var _occlusion_enabled := false
var _water_shader_enabled := true
var _water_nodes: Array[MeshInstance3D] = []
var _water_fallback_mat: StandardMaterial3D


func build(seed_value: int, quality: String = "medium", overrides: Dictionary = {}) -> void:
	world_seed = seed_value
	quality_profile = quality
	if overrides.has("tree_cell_size"):
		tree_cell_size = clampf(float(overrides["tree_cell_size"]), 50.0, 400.0)
	else:
		tree_cell_size = CELL_SIZE
	if overrides.has("impostors"):
		_impostors_enabled = str(overrides["impostors"]) != "0"
	if overrides.has("foliage_wind"):
		_foliage_wind_enabled = str(overrides["foliage_wind"]) != "0"
	if overrides.has("procedural_noise"):
		_procedural_noise_enabled = str(overrides["procedural_noise"]) != "0"
	if overrides.has("occlusion"):
		_occlusion_enabled = str(overrides["occlusion"]) == "1"
	if overrides.has("water_shader"):
		_water_shader_enabled = str(overrides["water_shader"]) != "0"

	_rng.seed = seed_value
	noise.seed = seed_value
	noise.frequency = 0.008
	noise.fractal_octaves = 4
	_init_materials()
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
	clutter.set_wind(_wind if _foliage_wind_enabled else 0.0)
	safe_spawn.y = surface_height_at(safe_spawn.x, safe_spawn.z) + 0.05


func _init_materials() -> void:
	# Shared PBR trim materials for cabins, bridges, signposts and ruins (Techniques 02, 04, 08, 27).
	_wood = MeshTools.textured(load("res://assets/textures/cabin_wood.png"), Color("d8cec2"))
	_wood.roughness = 0.90
	_wood.normal_enabled = true
	_wood.normal_texture = load("res://assets/textures/cabin_wood_normal.png")
	_wood.normal_scale = 0.85
	_wood.ao_enabled = true
	_wood.ao_texture = load("res://assets/textures/cabin_wood_orm.png")
	_wood.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_wood.ao_light_affect = 0.45
	_wood.roughness_texture = load("res://assets/textures/cabin_wood_orm.png")
	_wood.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	_wood.uv1_triplanar = true
	_wood.uv1_world_triplanar = true
	_wood.uv1_scale = Vector3(0.45, 0.45, 0.45)
	_wood.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_roof = MeshTools.textured(load("res://assets/textures/cabin_roof.png"), Color("c8d0cc"))
	_roof.roughness = 0.88
	_roof.normal_enabled = true
	_roof.normal_texture = load("res://assets/textures/cabin_roof_normal.png")
	_roof.normal_scale = 0.95
	_roof.uv1_triplanar = true
	_roof.uv1_world_triplanar = true
	_roof.uv1_scale = Vector3(0.42, 0.42, 0.42)
	_roof.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_stone = MeshTools.textured(load("res://assets/textures/mossy_stone.png"), Color("cfd4ce"))
	_stone.roughness = 0.94
	_stone.normal_enabled = true
	_stone.normal_texture = load("res://assets/textures/mossy_stone_normal.png")
	_stone.normal_scale = 0.9
	_stone.uv1_triplanar = true
	_stone.uv1_world_triplanar = true
	_stone.uv1_scale = Vector3(0.45, 0.45, 0.45)
	_stone.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_kenney_prop_mat = MeshTools.textured(load("res://assets/models/kenney/Textures/colormap.png"))
	_kenney_prop_mat.roughness = 0.86
	_kenney_prop_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	# Asphalt keeps StandardMaterial3D for full integration test compatibility while adding
	# mipmapped normal anti-shimmering and packed ORM (AO + roughness tire wear).
	_road = MeshTools.textured(load("res://assets/textures/asphalt.png"), Color.WHITE)
	_road.roughness = 0.90
	_road.metallic_specular = 0.32
	_road.normal_enabled = true
	_road.normal_texture = load("res://assets/textures/asphalt_normal.png")
	_road.normal_scale = 0.42
	_road.ao_enabled = true
	_road.ao_texture = load("res://assets/textures/asphalt_orm.png")
	_road.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_road.ao_light_affect = 0.28
	_road.roughness_texture = load("res://assets/textures/asphalt_orm.png")
	_road.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	_road.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func apply_settings(values: Dictionary) -> void:
	_foliage_wind_enabled = bool(values.get("foliage_wind_enabled", true))
	_impostors_enabled = bool(values.get("impostors_enabled", true))
	_refresh_feature_states()


func apply_feature_overrides(overrides: Dictionary) -> void:
	if overrides.has("foliage_wind"):
		_foliage_wind_enabled = str(overrides["foliage_wind"]) != "0"
	if overrides.has("impostors"):
		_impostors_enabled = str(overrides["impostors"]) != "0"
	if overrides.has("procedural_noise"):
		_procedural_noise_enabled = str(overrides["procedural_noise"]) != "0"
	if overrides.has("occlusion"):
		_occlusion_enabled = str(overrides["occlusion"]) == "1"
	if overrides.has("water_shader"):
		_water_shader_enabled = str(overrides["water_shader"]) != "0"
	if overrides.has("clutter_threads") and clutter != null:
		clutter.use_threads = str(overrides["clutter_threads"]) != "0"
	_refresh_feature_states()


func _refresh_feature_states() -> void:
	if ground_shader_material:
		ground_shader_material.set_shader_parameter("enable_procedural_noise", 1.0 if _procedural_noise_enabled else 0.0)
	if tree_shader_material:
		tree_shader_material.set_shader_parameter("wind_strength", _wind if _foliage_wind_enabled else 0.0)
		tree_shader_material.set_shader_parameter("translucency", 0.30 if quality_profile != "low" else 0.0)
	if grass_material:
		grass_material.set_shader_parameter("wind_strength", _wind if _foliage_wind_enabled else 0.0)
	if clutter:
		clutter.set_wind(_wind if _foliage_wind_enabled else 0.0)
	for imp in _impostor_nodes:
		if is_instance_valid(imp):
			imp.visible = _impostors_enabled
	for tree in _tree_nodes:
		if is_instance_valid(tree):
			tree.visibility_range_end = 132.0 if _impostors_enabled else 230.0
	for occ in _occluder_nodes:
		if is_instance_valid(occ):
			occ.visible = _occlusion_enabled
	for w in _water_nodes:
		if is_instance_valid(w):
			w.material_override = water_material if _water_shader_enabled else _water_fallback_mat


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
	ground_shader_material = ShaderMaterial.new()
	ground_shader_material.shader = load("res://assets/shaders/forest_terrain.gdshader")
	ground_shader_material.set_shader_parameter("albedo_tex", load("res://assets/textures/forest_floor.png"))
	ground_shader_material.set_shader_parameter("normal_tex", load("res://assets/textures/forest_floor_normal.png"))
	ground_shader_material.set_shader_parameter("rock_tex", load("res://assets/textures/mossy_stone.png"))
	ground_shader_material.set_shader_parameter("rock_normal_tex", load("res://assets/textures/mossy_stone_normal.png"))
	ground_shader_material.set_shader_parameter("macro_noise_tex", load("res://assets/textures/macro_noise.png"))
	ground_shader_material.set_shader_parameter("uv_scale", 220.0)
	ground_shader_material.set_shader_parameter("normal_strength", 0.92)
	ground_shader_material.set_shader_parameter("enable_procedural_noise", 1.0 if _procedural_noise_enabled else 0.0)
	ground_material = ground_shader_material
	var ground := MeshTools.mesh_node(self, visual, ground_material)
	ground.name = "ForestTerrain"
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
	# Batch all 100 dashed center road markings into 1 MultiMesh (Technique 21: -99 draw calls).
	var line_mat := MeshTools.material(Color("c9b15e"), 0.72)
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.12, 0.012, 4.6)
	var dash_transforms: Array[Transform3D] = []
	for z in range(-495, 500, 10):
		dash_transforms.append(Transform3D(Basis.IDENTITY, Vector3(0, ROAD_SURFACE_Y + 0.008, z)))
	var dashes := _multimesh(dash_mesh, dash_transforms, line_mat, 380.0, _road_visual, false)
	dashes.name = "RoadCenterDashes"

	var white := MeshTools.material(Color("bdbdb0"), 0.72)
	for side in [-1.0, 1.0]:
		var stripe := MeshTools.box(_road_visual, Vector3(0.12, 0.012, MAP_SIZE), Vector3(side * 5.65, ROAD_SURFACE_Y + 0.008, 0), white)
		stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var dirt := MeshTools.textured(load("res://assets/textures/forest_floor.png"), Color("6c6a5a"))
	dirt.roughness = 0.96
	dirt.uv1_scale = Vector3(0.4, 0.4, 1.0)
	dirt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_commit_surface(_road_visual, shoulder, dirt, "ShoulderVisual")
	_build_shoulder_collision(shoulder)


func _build_road_shoulders() -> void:
	if _road_visual == null or _kenney_prop_mat == null:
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
	_multimesh(rock_mesh, rocks, _kenney_prop_mat, 140.0, _road_visual)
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
	_multimesh(tuft, tufts, grass, 90.0, _road_visual, false)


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
	_water_fallback_mat = MeshTools.material(Color(0.08, 0.22, 0.25, 0.78), 0.18, 0.1)
	_water_fallback_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_material = ShaderMaterial.new()
	water_material.shader = load("res://assets/shaders/forest_water.gdshader")
	water_material.set_shader_parameter("noise_tex", load("res://assets/textures/macro_noise.png"))
	water_material.set_shader_parameter("daylight", _daylight)
	water_material.set_shader_parameter("rain_intensity", _wetness)
	_water_nodes.clear()
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3(1.25, 0.16, 3.0)
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.09
	post_mesh.bottom_radius = 0.11
	post_mesh.height = 1.85
	post_mesh.radial_segments = 6

	for side in [-1.0, 1.0]:
		# Curved water ribbon following the exact terrain riverbed sine wave (zero dry gaps or clipping).
		var river_mesh := _river_ribbon_mesh(side, 80, 22.0, -1.05)
		var water_node := MeshTools.mesh_node(self, river_mesh, water_material if _water_shader_enabled else _water_fallback_mat)
		water_node.name = "River_%s" % ("Left" if side < 0.0 else "Right")
		water_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_water_nodes.append(water_node)

		# Batched wooden bridges: 1 MultiMesh + 1 BoxShape3D collider per bridge (-90 draw calls & -90 physics bodies).
		for z in [-180.0, 60.0, 280.0]:
			var planks: Array[Transform3D] = []
			var posts: Array[Transform3D] = []
			for plank in 16:
				var px: float = side * 175.0 - 10.0 + plank * 1.3
				planks.append(Transform3D(Basis.IDENTITY, Vector3(px, 0.4, z)))
				if plank == 0 or plank == 5 or plank == 10 or plank == 15:
					posts.append(Transform3D(Basis.IDENTITY, Vector3(px, -0.35, z - 1.35)))
					posts.append(Transform3D(Basis.IDENTITY, Vector3(px, -0.35, z + 1.35)))
			_multimesh(plank_mesh, planks, _wood, 260.0, self, true)
			_multimesh(post_mesh, posts, _wood, 220.0, self, false)
			# Single clean collision slab matching the exact 16-plank span and top height (0.4 + 0.08 = 0.48).
			var body := StaticBody3D.new()
			body.name = "BridgeCollider_%s_%d" % ["L" if side < 0.0 else "R", int(z)]
			body.collision_layer = 1
			body.collision_mask = 0
			var shape := BoxShape3D.new()
			shape.size = Vector3(20.75, 0.16, 3.0)
			var col := CollisionShape3D.new()
			col.shape = shape
			col.position = Vector3(side * 175.0 - 0.25, 0.4, z)
			body.add_child(col)
			add_child(body)


func _river_ribbon_mesh(side: float, segments: int, width: float, y: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var freq := 0.012 if side < 0.0 else 0.011
	var half_w := width * 0.5
	for i in segments + 1:
		var t := float(i) / float(segments)
		var z := lerpf(-HALF_SIZE, HALF_SIZE, t)
		var cx := side * 175.0 + sin(z * freq) * 10.0
		vertices.append(Vector3(cx - half_w, y, z))
		vertices.append(Vector3(cx + half_w, y, z))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(Vector2(0.0, t * 40.0))
		uvs.append(Vector2(1.0, t * 40.0))
	for i in segments:
		var a := i * 2
		var b := a + 1
		var c := a + 2
		var d := a + 3
		indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _pine_impostor_mesh() -> ArrayMesh:
	# Technique 23: 100% OPAQUE crossed stylized pine silhouette (zero alpha-discard, full Early-Z!).
	# Trunk quad + 3 layered triangular tiers on 2 perpendicular planes (16 triangles total per tree).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_col := Color(0.44, 0.27, 0.16)
	var tiers := [
		[0.42, 1.18, 0.88, Color(0.24, 0.45, 0.23), Color(0.18, 0.34, 0.19)],
		[0.95, 1.72, 0.68, Color(0.27, 0.49, 0.25), Color(0.20, 0.38, 0.21)],
		[1.48, 2.32, 0.46, Color(0.31, 0.54, 0.28), Color(0.23, 0.42, 0.23)],
	]
	for k in 2:
		var angle := float(k) * PI * 0.5
		var r := Vector3(cos(angle), 0.0, sin(angle))
		var n := Vector3(-sin(angle), 0.25, cos(angle)).normalized()
		# Trunk (2 triangles)
		var tw := 0.13
		var t0 := -r * tw
		var t1 := r * tw
		var t2 := r * (tw * 0.7) + Vector3.UP * 0.52
		var t3 := -r * (tw * 0.7) + Vector3.UP * 0.52
		for tri in [[t0, t1, t2, 1.0, 1.0, 0.78], [t0, t2, t3, 1.0, 0.78, 0.78]]:
			st.set_color(trunk_col); st.set_normal(n); st.set_uv(Vector2(0.5, tri[3])); st.add_vertex(tri[0])
			st.set_color(trunk_col); st.set_normal(n); st.set_uv(Vector2(0.5, tri[4])); st.add_vertex(tri[1])
			st.set_color(trunk_col); st.set_normal(n); st.set_uv(Vector2(0.5, tri[5])); st.add_vertex(tri[2])
		# 3 pine crown tiers (2 triangles per tier: lit left half + shaded right half for 3D depth)
		for tier in tiers:
			var yb: float = tier[0]
			var yt: float = tier[1]
			var hw: float = tier[2]
			var cl: Color = tier[3]
			var cr: Color = tier[4]
			var v_top := Vector3(0.0, yt, 0.0)
			var v_mid := Vector3(0.0, yb - 0.06, 0.0)
			var v_left := -r * hw + Vector3.UP * yb
			var v_right := r * hw + Vector3.UP * yb
			var uv_b := 1.0 - yb / 2.32
			var uv_t := 1.0 - yt / 2.32
			st.set_color(cl); st.set_normal(n); st.set_uv(Vector2(0.5, uv_t)); st.add_vertex(v_top)
			st.set_color(cl); st.set_normal(n); st.set_uv(Vector2(0.0, uv_b)); st.add_vertex(v_left)
			st.set_color(cl); st.set_normal(n); st.set_uv(Vector2(0.5, uv_b)); st.add_vertex(v_mid)
			st.set_color(cr); st.set_normal(n); st.set_uv(Vector2(0.5, uv_t)); st.add_vertex(v_top)
			st.set_color(cr); st.set_normal(n); st.set_uv(Vector2(0.5, uv_b)); st.add_vertex(v_mid)
			st.set_color(cr); st.set_normal(n); st.set_uv(Vector2(1.0, uv_b)); st.add_vertex(v_right)
	return st.commit()


func _build_vegetation() -> void:
	var colormap: Texture2D = load("res://assets/models/kenney/Textures/colormap.png")
	tree_shader_material = ShaderMaterial.new()
	tree_shader_material.shader = load("res://assets/shaders/foliage_wind.gdshader")
	tree_shader_material.set_shader_parameter("albedo_tex", colormap)
	tree_shader_material.set_shader_parameter("wind_strength", _wind if _foliage_wind_enabled else 0.0)
	tree_shader_material.set_shader_parameter("translucency", 0.30 if quality_profile != "low" else 0.0)
	tree_material = tree_shader_material

	impostor_material = ShaderMaterial.new()
	impostor_material.shader = load("res://assets/shaders/tree_impostor.gdshader")

	var pine_scene: Node3D = load("res://assets/models/kenney/pine.glb").instantiate()
	var crooked_scene: Node3D = load("res://assets/models/kenney/pine-crooked.glb").instantiate()
	var rock_scene: Node3D = load("res://assets/models/kenney/rocks.glb").instantiate()
	var pine_mesh := MeshTools.first_mesh(pine_scene).mesh
	var crooked_mesh := MeshTools.first_mesh(crooked_scene).mesh
	var rock_mesh := MeshTools.first_mesh(rock_scene).mesh
	pine_scene.free()
	crooked_scene.free()
	rock_scene.free()
	var impostor_mesh := _pine_impostor_mesh()

	var cells: Dictionary = {}
	var cell_colliders: Dictionary = {}
	var rocks: Array[Transform3D] = []
	tree_obstacles.clear()
	_tree_nodes.clear()
	_impostor_nodes.clear()

	# Keep exact RNG sequence for deterministic tree positions and collision obstacles across profiles & LAN!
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
		var cell := Vector2i(floori(x / tree_cell_size), floori(z / tree_cell_size))
		if not cells.has(cell):
			cells[cell] = [[], [], []]  # [pine, crooked, all_impostors]
			var body := StaticBody3D.new()
			body.name = "TreeColliders_%d_%d" % [cell.x, cell.y]
			body.collision_layer = 1
			body.collision_mask = 0
			add_child(body)
			cell_colliders[cell] = body
		cells[cell][0 if kind != 0 else 1].append(transform)
		cells[cell][2].append(transform)
		var collision := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.26 * scale_value
		shape.height = 3.0
		collision.shape = shape
		collision.position = Vector3(x, tree_y + 1.5, z)
		(cell_colliders[cell] as StaticBody3D).add_child(collision)
		tree_obstacles.append(Vector3(x, shape.radius, z))

	for i in 180:
		var x := _rng.randf_range(-460, 460)
		var z := _rng.randf_range(-460, 460)
		if absf(x) < 12: continue
		var rock_scale := _rng.randf_range(1.5, 3.8)
		var rock_y := footprint_min_height(x, z, 0.42 * rock_scale) - 0.05 * rock_scale
		rocks.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * rock_scale), Vector3(x, rock_y, z)))

	var full_dist := 120.0 if _impostors_enabled else 230.0
	var imp_cells: Dictionary = {}
	for cell in cells:
		for kind in 2:
			var transforms: Array = cells[cell][kind]
			if transforms.is_empty(): continue
			var inst := _multimesh(crooked_mesh if kind == 1 else pine_mesh, transforms, tree_material, full_dist, self, true, 18.0, Vector3(1.5, 1.0, 1.5))
			_tree_nodes.append(inst)
		for xf in cells[cell][2]:
			var ic := Vector2i(floori(xf.origin.x / 200.0), floori(xf.origin.z / 200.0))
			if not imp_cells.has(ic): imp_cells[ic] = []
			imp_cells[ic].append(xf)
	# Distant opaque billboard impostors grouped in 200 m cells (-75% impostor draw calls, zero alpha discard!).
	for ic in imp_cells:
		var imp := _multimesh(impostor_mesh, imp_cells[ic], impostor_material, 320.0, self, false, 25.0, Vector3(1.0, 0.5, 1.0))
		imp.visibility_range_begin = 104.0
		imp.visibility_range_begin_margin = 16.0
		imp.visible = _impostors_enabled
		_impostor_nodes.append(imp)

	# Partition rocks into 200 m cells instead of 1 map-wide MultiMesh.
	var rock_cells: Dictionary = {}
	for xf in rocks:
		var rc := Vector2i(floori(xf.origin.x / 200.0), floori(xf.origin.z / 200.0))
		if not rock_cells.has(rc): rock_cells[rc] = []
		rock_cells[rc].append(xf)
	for rc in rock_cells:
		_multimesh(rock_mesh, rock_cells[rc], _kenney_prop_mat, 180.0)


func _multimesh(mesh: Mesh, transforms: Array, material: Material, visibility: float, parent: Node = null, cast_shadow: bool = true, fade_margin: float = 20.0, aabb_pad: Vector3 = Vector3.ZERO) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	var min_p := Vector3(INF, INF, INF)
	var max_p := Vector3(-INF, -INF, -INF)
	var track_aabb := aabb_pad != Vector3.ZERO
	for i in transforms.size():
		var xf: Transform3D = transforms[i]
		mm.set_instance_transform(i, xf)
		if track_aabb:
			min_p = min_p.min(xf.origin)
			max_p = max_p.max(xf.origin)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.material_override = material
	instance.visibility_range_end = visibility
	instance.visibility_range_end_margin = fade_margin
	instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if not cast_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if track_aabb and not transforms.is_empty():
		var pad := Vector3(5.0, 12.0, 5.0) + aabb_pad
		instance.custom_aabb = AABB(min_p - Vector3(pad.x, 2.0, pad.z), (max_p - min_p) + Vector3(pad.x * 2.0, pad.y, pad.z * 2.0))
	(parent if parent else self).add_child(instance)
	return instance


func _build_undergrowth() -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for blade in 3:
		var angle := blade * PI / 3.0
		var right := Vector3(cos(angle), 0, sin(angle)) * 0.24
		var base := vertices.size()
		vertices.append_array(PackedVector3Array([-right, right, right * 0.2 + Vector3.UP * 0.65, -right * 0.2 + Vector3.UP * 0.65]))
		colors.append_array(PackedColorArray([Color(0.32, 0.38, 0.22), Color(0.32, 0.38, 0.22), Color(0.55, 0.68, 0.38), Color(0.55, 0.68, 0.38)]))
		for i in 4: normals.append(Vector3.UP)
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	grass_material = ShaderMaterial.new()
	grass_material.shader = load("res://assets/shaders/clutter_wind.gdshader")
	grass_material.set_shader_parameter("wind_strength", _wind if _foliage_wind_enabled else 0.0)
	grass_material.set_shader_parameter("snow_tint", Color("807044"))

	# Partition 4,200 undergrowth instances into 100 m spatial cells so frustum culling actually works!
	var cells: Dictionary = {}
	for i in 4200:
		var x := _rng.randf_range(-450, 450)
		var z := _rng.randf_range(-450, 450)
		if absf(x) < 10: continue
		var scale_value := _rng.randf_range(0.55, 1.5)
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale_value), Vector3(x, surface_height_at(x, z), z))
		var cell := Vector2i(floori(x / 100.0), floori(z / 100.0))
		if not cells.has(cell): cells[cell] = []
		cells[cell].append(xf)
	for cell in cells:
		_multimesh(mesh, cells[cell], grass_material, 82.0, self, false, 15.0, Vector3(0.4, 0.2, 0.4))


func _near_reserved(x: float, z: float) -> bool:
	for p in [Vector2(-32, -22), Vector2(48, -45), Vector2(-55, 55), Vector2(-75, -90), Vector2(95, 130), Vector2(-110, 210), Vector2(120, -220), Vector2(-250, -130), Vector2(260, 180), Vector2(70, -80)]:
		if Vector2(x, z).distance_to(p) < 10: return true
	return false


func _build_cabins() -> void:
	_occluder_nodes.clear()
	fire_entries.clear()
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
	# Technique 21 (Draw call batching): merge all cabin wood boxes into 1 ArrayMesh,
	# all 4 stone corner pillars into 1 ArrayMesh, and keep 1 StaticBody3D for all cabin colliders!
	var wood_boxes := [
		[Vector3(7.2, 0.06, 6.2), Vector3(0, 0.0, -0.05), false],
		[Vector3(3.3, 0.06, 1.6), Vector3(0, 0.0, 4.15), false],
		[Vector3(7.2, 2.85, 0.22), Vector3(0, 1.42, -3.15), true],
		[Vector3(0.22, 2.85, 6.2), Vector3(-3.55, 1.42, -0.05), true],
		[Vector3(0.22, 2.85, 6.2), Vector3(3.55, 1.42, -0.05), true],
		[Vector3(1.9, 2.85, 0.22), Vector3(-2.65, 1.42, 3.2), true],
		[Vector3(1.9, 2.85, 0.22), Vector3(2.65, 1.42, 3.2), true],
		[Vector3(3.4, 0.42, 0.22), Vector3(0, 2.64, 3.2), true],
		[Vector3(1.8, 0.12, 0.9), Vector3(2.45, 0.95, -2.5), true],
		[Vector3(0.15, 0.9, 0.15), Vector3(2.45, 0.45, -2.5), true],
	]
	var wood_st := SurfaceTool.new()
	wood_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cabin_body := StaticBody3D.new()
	cabin_body.name = "CabinCollider"
	cabin_body.collision_layer = 1
	cabin_body.collision_mask = 0
	root.add_child(cabin_body)
	for entry in wood_boxes:
		var sz: Vector3 = entry[0]
		var pos: Vector3 = entry[1]
		var solid: bool = entry[2]
		_append_box(wood_st, sz, pos)
		if solid:
			var col := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = sz
			col.shape = shape
			col.position = pos
			cabin_body.add_child(col)
	var wood_mesh := MeshTools.mesh_node(root, wood_st.commit(), _wood)
	wood_mesh.name = "CabinWood"
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(8.2, 2.0, 7.2)
	MeshTools.mesh_node(root, roof_mesh, _roof, Vector3(0, 3.55, 0))
	var stone_st := SurfaceTool.new()
	stone_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in [-3.25, 3.25]:
		for z in [-2.8, 2.8]:
			_append_box(stone_st, Vector3(0.18, 3.0, 0.18), Vector3(x, 1.65, z))
	var stone_mesh := MeshTools.mesh_node(root, stone_st.commit(), _stone)
	stone_mesh.name = "CabinPillars"
	# Optional solid occluders on back/side cabin walls (Technique 20, toggleable for A/B validation).
	var occ := OccluderInstance3D.new()
	var occ_box := BoxOccluder3D.new()
	occ_box.size = Vector3(6.8, 2.6, 0.2)
	occ.occluder = occ_box
	occ.position = Vector3(0, 1.4, -3.15)
	occ.visible = _occlusion_enabled
	root.add_child(occ)
	_occluder_nodes.append(occ)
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


static func _append_box(st: SurfaceTool, size: Vector3, pos: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var arrays := bm.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for idx in indices:
		st.set_normal(norms[idx])
		st.set_uv(uvs[idx])
		st.add_vertex(verts[idx] + pos)


func _campfire(pos: Vector3) -> void:
	var basket := load("res://assets/models/kenney/fire-basket.glb").instantiate() as Node3D
	add_child(basket)
	basket.position = pos
	basket.scale = Vector3.ONE * 2.0
	_apply_kenney(basket)
	var group := Vfx.campfire_group(self, pos + Vector3.UP * 0.15)
	var light: OmniLight3D = group["light"]
	fire_lights.append(light)
	fire_entries.append({"pos": pos, "light": light, "emitters": group["emitters"]})


func _build_ruins() -> void:
	var crypt := load("res://assets/models/kenney/crypt.glb").instantiate() as Node3D
	add_child(crypt)
	crypt.position = Vector3(70, footprint_min_height(70.0, -80.0, 4.2) - 0.12, -80)
	crypt.scale = Vector3.ONE * 7.0
	_apply_kenney(crypt)


func _apply_kenney(node: Node) -> void:
	if node is MeshInstance3D:
		node.material_override = _kenney_prop_mat
	for child in node.get_children():
		_apply_kenney(child)


func set_season(season: String, snow: float = 0.0) -> void:
	_season = season
	_snow_cover = snow
	_update_ground()
	if clutter: clutter.set_season(season, snow)
	var tree_col: Color = {"spring": Color("b8df9f"), "summer": Color("96bc82"), "autumn": Color("d8ab74"), "winter": Color("9eafb2")}.get(season, Color.WHITE)
	if tree_shader_material:
		tree_shader_material.set_shader_parameter("season_tint", tree_col)
		tree_shader_material.set_shader_parameter("snow_cover", snow)
	if impostor_material:
		impostor_material.set_shader_parameter("season_tint", tree_col)
		impostor_material.set_shader_parameter("snow_cover", snow)
	if grass_material:
		var gcol: Color = {"spring": Color("a2c886"), "summer": Color("88b072"), "autumn": Color("b5a066"), "winter": Color("a2aea8")}.get(season, Color("92b076"))
		grass_material.set_shader_parameter("snow_tint", gcol.lerp(Color("dce6ea"), clampf(snow, 0.0, 1.0) * 0.78))


func set_weather(wetness: float, snow: float, wind: float = 0.35) -> void:
	_wetness = clampf(wetness, 0.0, 1.0)
	_snow_cover = clampf(snow, 0.0, 1.0)
	_wind = clampf(wind, 0.0, 1.4)
	if ground_shader_material:
		ground_shader_material.set_shader_parameter("wetness", _wetness)
		ground_shader_material.set_shader_parameter("snow_cover", _snow_cover)
	if _road_surface_material:
		_road_surface_material.roughness = lerpf(0.90, 0.24, _wetness)
		_road_surface_material.metallic_specular = lerpf(0.32, 0.78, _wetness)
		_road_surface_material.albedo_color = Color.WHITE.lerp(Color(0.76, 0.78, 0.80), _wetness * 0.6)
	if water_material:
		water_material.set_shader_parameter("rain_intensity", _wetness)
	if tree_shader_material:
		tree_shader_material.set_shader_parameter("wind_strength", _wind if _foliage_wind_enabled else 0.0)
		tree_shader_material.set_shader_parameter("snow_cover", _snow_cover)
	if impostor_material:
		impostor_material.set_shader_parameter("snow_cover", _snow_cover)
	if grass_material:
		grass_material.set_shader_parameter("wind_strength", _wind if _foliage_wind_enabled else 0.0)
		grass_material.set_shader_parameter("wetness", _wetness)
	if clutter:
		clutter.set_wind(_wind if _foliage_wind_enabled else 0.0)
		clutter.set_wetness(_wetness)
		if absf(clutter._snow - _snow_cover) > 0.05:
			clutter.set_season(_season, _snow_cover)
	_update_ground()


func _update_ground() -> void:
	if not ground_shader_material: return
	var tint: Color = {"spring": Color("d4e2c2"), "summer": Color("d8dec0"), "autumn": Color("e2d7be"), "winter": Color("d0dad8")}.get(_season, Color("e2d7be"))
	ground_shader_material.set_shader_parameter("season_tint", tint)
	ground_shader_material.set_shader_parameter("snow_cover", _snow_cover)


## Campfire lights breathe with a cheap two-sine flicker and distance-cull far lights & particles
## (Technique 06 & 12: keeps only campfires within 68 m active visually; near_fire() logic unchanged).
func flicker_fires(time: float, camera_pos: Vector3 = Vector3.INF) -> void:
	var has_cam := camera_pos.is_finite()
	var max_dist_sq := 68.0 * 68.0
	var fade_start := 48.0
	for i in fire_entries.size():
		var entry: Dictionary = fire_entries[i]
		var light: OmniLight3D = entry["light"]
		if not is_instance_valid(light): continue
		var pos: Vector3 = entry["pos"]
		var active := true
		var dist_fade := 1.0
		if has_cam:
			var d_sq := camera_pos.distance_squared_to(pos)
			active = d_sq < max_dist_sq
			if active and d_sq > fade_start * fade_start:
				dist_fade = 1.0 - smoothstep(fade_start, 68.0, sqrt(d_sq))
		light.visible = active
		if active:
			var flicker := 2.35 + sin(time * 13.0 + i * 1.7) * 0.28 + sin(time * 23.0 + i) * 0.18
			light.light_energy = flicker * dist_fade
		for emitter in entry["emitters"]:
			if is_instance_valid(emitter):
				emitter.visible = active
				if emitter.emitting != active:
					emitter.emitting = active


func set_daylight(value: float, sky_reflect: Color = Color("6e8892")) -> void:
	_daylight = clampf(value, 0.0, 1.0)
	if water_material:
		water_material.set_shader_parameter("daylight", _daylight)
		water_material.set_shader_parameter("sky_reflect_color", sky_reflect)
	if tree_shader_material:
		var back_col := Color("3b5a78").lerp(Color("8ea058"), _daylight)
		tree_shader_material.set_shader_parameter("backlight_color", back_col)
	_update_ground()
