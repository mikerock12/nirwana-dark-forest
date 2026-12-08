class_name ForestWorld
extends Node3D

const MAP_SIZE := 1000.0
const HALF_SIZE := MAP_SIZE * 0.5
const ROAD_WIDTH := 12.0
const CELL_SIZE := 200.0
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
var safe_spawn := Vector3(-25, 0, 10)
var _rng := RandomNumberGenerator.new()
var _wood: StandardMaterial3D
var _roof: StandardMaterial3D
var _stone: StandardMaterial3D
var _road: StandardMaterial3D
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
	_road = MeshTools.material(Color("252a2c"), 0.72)
	_build_terrain()
	_build_road()
	_build_water()
	_build_vegetation()
	_build_undergrowth()
	_build_cabins()
	_build_ruins()
	clutter = GroundClutter.new()
	clutter.name = "GroundClutter"
	add_child(clutter)
	clutter.setup(self, quality)
	clutter.set_season(_season, _snow_cover)
	safe_spawn.y = height_at(safe_spawn.x, safe_spawn.z) + 0.1


func height_at(x: float, z: float) -> float:
	var edge := maxf(absf(x), absf(z))
	var cliffs := pow(maxf(0.0, (edge - 455.0) / 45.0), 2.0) * 65.0
	var hills := noise.get_noise_2d(x, z) * 12.0 + sin(x * 0.018) * cos(z * 0.014) * 3.0
	var road_flat := smoothstep(7.0, 20.0, absf(x))
	var river_left := absf(x - (-175.0 + sin(z * 0.012) * 10.0))
	var river_right := absf(x - (175.0 + sin(z * 0.011) * 10.0))
	var river := 1.0 - smoothstep(5.0, 15.0, minf(river_left, river_right))
	# Under the asphalt the ground sits a few centimetres below the road top (-0.02) so it never covers it.
	var land := lerpf(-0.08, hills, road_flat) + cliffs
	for point in CABIN_POINTS:
		var distance := Vector2(x, z).distance_to(point)
		if distance < 9.0:
			var level := noise.get_noise_2d(point.x, point.y) * 12.0 + sin(point.x * 0.018) * cos(point.y * 0.014) * 3.0
			land = lerpf(land, level, 1.0 - smoothstep(4.0, 9.0, distance))
	return lerpf(land, -1.8, river)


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


func safe_position(near: Vector3, minimum: float = 12.0, maximum: float = 30.0) -> Vector3:
	for attempt in 32:
		var angle := _rng.randf() * TAU
		var distance := _rng.randf_range(minimum, maximum)
		var p := near + Vector3(cos(angle) * distance, 0, sin(angle) * distance)
		p.x = clampf(p.x, -440, 440)
		p.z = clampf(p.z, -440, 440)
		if absf(p.x) < 18 or is_sheltered(p):
			continue
		p.y = height_at(p.x, p.z) + 0.2
		return p
	return safe_spawn


func _build_terrain() -> void:
	var resolution := 100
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
			vertices.append(Vector3(wx, height_at(wx, wz), wz))
			# Large-scale patches (moss, bare soil, leaf litter) so the tiled texture does not repeat visibly.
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
	ground_material = MeshTools.textured(load("res://assets/textures/forest_floor.png"), Color("b4a47e"))
	ground_material.uv1_scale = Vector3(220, 220, 1)  # one tile every ~4.5 m
	ground_material.roughness = 0.94
	ground_material.vertex_color_use_as_albedo = true
	ground_material.normal_enabled = true
	ground_material.normal_texture = load("res://assets/textures/forest_floor_normal.png")
	ground_material.normal_scale = 0.9
	ground_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var ground := MeshTools.mesh_node(self, mesh, ground_material)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	ground.add_child(body)


func _build_road() -> void:
	MeshTools.box(self, Vector3(ROAD_WIDTH, 0.16, MAP_SIZE), Vector3(0, -0.10, 0), _road, true)
	var line_mat := MeshTools.material(Color("d4bd68"), 0.65)
	var white := MeshTools.material(Color("c9c9b9"), 0.65)
	for z in range(-495, 500, 10):
		MeshTools.box(self, Vector3(0.16, 0.025, 5.2), Vector3(0, 0.005, z), line_mat)
	for side in [-1.0, 1.0]:
		MeshTools.box(self, Vector3(0.15, 0.025, MAP_SIZE), Vector3(side * 5.65, 0.006, 0), white)
	for z in [-300.0, -100.0, 120.0, 310.0]:
		for side in [-1.0, 1.0]:
			var x: float = side * 9.2
			var y := height_at(x, z)
			MeshTools.cylinder(self, 0.10, 4.5, Vector3(x, y + 2.25, z), _wood, 8)
			MeshTools.box(self, Vector3(2.4, 0.8, 0.12), Vector3(x, y + 4.0, z), _wood)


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
	for i in 3200:
		var x := _rng.randf_range(-465, 465)
		var z := _rng.randf_range(-465, 465)
		if absf(x) < 16 or Vector2(x + 25, z - 10).length() < 16:
			continue
		if _near_reserved(x, z):
			continue
		var kind := i % 4
		var scale_value := _rng.randf_range(2.3, 4.4)
		var transform := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale_value), Vector3(x, height_at(x, z), z))
		var cell := Vector2i(floori(x / CELL_SIZE), floori(z / CELL_SIZE))
		if not cells.has(cell): cells[cell] = [[], []]
		cells[cell][0 if kind != 0 else 1].append(transform)
		var body := StaticBody3D.new()
		body.position = Vector3(x, height_at(x, z) + 1.5, z)
		body.collision_layer = 1
		body.collision_mask = 0
		var collision := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.26 * scale_value
		shape.height = 3.0
		collision.shape = shape
		body.add_child(collision)
		add_child(body)
	for i in 180:
		var x := _rng.randf_range(-460, 460)
		var z := _rng.randf_range(-460, 460)
		if absf(x) < 12: continue
		rocks.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(1.5, 3.8)), Vector3(x, height_at(x, z), z)))
	for cell in cells:
		for kind in 2:
			var transforms: Array = cells[cell][kind]
			if transforms.is_empty(): continue
			_multimesh(crooked_mesh if kind == 1 else pine_mesh, transforms, tree_material, 230.0)
	_multimesh(rock_mesh, rocks, tree_material, 180.0)


func _multimesh(mesh: Mesh, transforms: Array, material: Material, visibility: float) -> void:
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
	add_child(instance)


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
		transforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale_value), Vector3(x, height_at(x, z), z)))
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
	camp.y = height_at(camp.x, camp.z) + 0.15
	fire_positions.append(camp)
	_campfire(camp)


func _cabin(at: Vector2, variant: int) -> void:
	var root := Node3D.new()
	root.position = Vector3(at.x, height_at(at.x, at.y), at.y)
	root.rotation.y = (variant % 4) * PI * 0.5
	add_child(root)
	MeshTools.box(root, Vector3(7.4, 0.3, 6.4), Vector3(0, 0.1, 0), _wood, true)
	MeshTools.box(root, Vector3(7.4, 2.9, 0.25), Vector3(0, 1.6, -3.1), _wood, true)
	for side in [-1.0, 1.0]:
		MeshTools.box(root, Vector3(0.25, 2.9, 6.4), Vector3(side * 3.55, 1.6, 0), _wood, true)
	MeshTools.box(root, Vector3(2.2, 2.9, 0.25), Vector3(-2.55, 1.6, 3.1), _wood, true)
	MeshTools.box(root, Vector3(2.2, 2.9, 0.25), Vector3(2.55, 1.6, 3.1), _wood, true)
	MeshTools.box(root, Vector3(2.9, 0.5, 0.25), Vector3(0, 2.65, 3.1), _wood, true)
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(8.2, 2.0, 7.2)
	MeshTools.mesh_node(root, roof_mesh, _roof, Vector3(0, 3.55, 0))
	for x in [-3.25, 3.25]:
		for z in [-2.8, 2.8]:
			MeshTools.box(root, Vector3(0.18, 3.0, 0.18), Vector3(x, 1.65, z), _stone)
	var table := MeshTools.box(root, Vector3(1.8, 0.12, 0.9), Vector3(1.7, 0.95, -1.5), _wood, true)
	MeshTools.box(root, Vector3(0.15, 0.9, 0.15), Vector3(1.7, 0.45, -1.5), _wood, true)
	var world_center := root.global_position
	shelters.append(AABB(world_center - Vector3(3.3, 0, 2.8), Vector3(6.6, 3.2, 5.6)))
	var fire := root.global_position + root.basis * Vector3(-1.4, 0.35, -1.1)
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
	crypt.position = Vector3(70, height_at(70, -80), -80)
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
