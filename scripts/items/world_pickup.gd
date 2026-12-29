class_name WorldPickup
extends Node3D

var instance_id := ""
var item_id := ""
var count := 1
var display_name := ""
var _item_holder: Node3D
var _ring: MeshInstance3D
var _time := 0.0


func setup(id: String, type: String, amount: int, label: String, ground_normal: Vector3 = Vector3.UP) -> void:
	instance_id = id
	item_id = type
	count = amount
	display_name = label
	_build(ground_normal)


func _build(ground_normal: Vector3) -> void:
	_item_holder = Node3D.new()
	_item_holder.position.y = 0.22
	add_child(_item_holder)
	var color := Color("b7a476")
	if item_id.contains("ammo"): color = Color("8b9b61")
	elif item_id in ["medkit", "bandage"]: color = Color("d8d5c5")
	elif item_id in ["fruit", "raw_meat", "cooked_meat"]: color = Color("a85242")
	elif item_id in ["water"]: color = Color("5b9db5")
	var mat := MeshTools.material(color, 0.55, 0.1)
	if item_id in ["knife", "machete", "bat", "axe", "pistol", "revolver", "smg", "shotgun", "rifle", "hunting_rifle"]:
		var holder := Node3D.new()
		_item_holder.add_child(holder)
		CharacterVisual.build_weapon_model(holder, item_id)
		holder.scale = Vector3.ONE * 1.5
		holder.rotation = Vector3(0, 0, PI * 0.5) if item_id in ["knife", "machete", "bat", "axe"] else Vector3.ZERO
		holder.position.y = 0.05
	elif item_id in ["raw_meat", "cooked_meat", "fruit"]:
		MeshTools.sphere(_item_holder, 0.24, Vector3.ZERO, mat, Vector3(1.2, 0.65, 0.9))
	elif item_id == "water":
		MeshTools.cylinder(_item_holder, 0.12, 0.42, Vector3.ZERO, mat, 12)
	else:
		MeshTools.box(_item_holder, Vector3(0.4, 0.28, 0.32), Vector3.ZERO, mat)
		if item_id in ["medkit", "bandage"]:
			MeshTools.box(_item_holder, Vector3(0.22, 0.04, 0.06), Vector3(0, 0.15, 0), MeshTools.material(Color("a13d35")))
			MeshTools.box(_item_holder, Vector3(0.06, 0.04, 0.22), Vector3(0, 0.15, 0), MeshTools.material(Color("a13d35")))
	_ring = MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.32
	mesh.outer_radius = 0.38
	mesh.rings = 24
	mesh.ring_segments = 6
	_ring.mesh = mesh
	var glow := MeshTools.material(Color("b7d6a0"))
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.material_override = glow
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visibility_range_end = 55.0
	_ring.position.y = 0.04
	if ground_normal.length_squared() > 0.1:
		var up := ground_normal.normalized()
		if absf(up.dot(Vector3.UP)) < 0.9999:
			var axis := Vector3.UP.cross(up).normalized()
			var angle := acos(clampf(Vector3.UP.dot(up), -1.0, 1.0))
			_ring.basis = Basis(axis, angle)
	add_child(_ring)
	# Distance-cull small item meshes beyond 58 m to save distant draw calls.
	for child in _item_holder.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).visibility_range_end = 58.0
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Weapons and ammo throw a faint light column so they can be spotted between the trees.
	var weapon := item_id in ["knife", "machete", "bat", "axe", "pistol", "revolver", "smg", "shotgun", "rifle", "hunting_rifle"]
	if weapon or item_id.begins_with("ammo"):
		var beam := MeshInstance3D.new()
		var column := CylinderMesh.new()
		column.top_radius = 0.02
		column.bottom_radius = 0.05 if weapon else 0.04
		column.height = 3.2 if weapon else 2.0
		column.radial_segments = 8
		column.cap_top = false
		column.cap_bottom = false
		beam.mesh = column
		var light := StandardMaterial3D.new()
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		light.albedo_color = Color(1.0, 0.78, 0.35, 0.2) if weapon else Color(0.6, 0.95, 0.5, 0.15)
		light.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam.material_override = light
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.visibility_range_end = 70.0
		beam.position.y = column.height * 0.5 + 0.04
		add_child(beam)


func _process(delta: float) -> void:
	_time += delta
	if _item_holder:
		var cam := get_viewport().get_camera_3d()
		if cam != null and global_position.distance_squared_to(cam.global_position) > 48.0 * 48.0:
			return
		_item_holder.rotation.y += delta * 0.8
		_item_holder.position.y = 0.22 + sin(_time * 2.2) * 0.04
