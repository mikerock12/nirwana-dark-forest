class_name WorldPickup
extends Node3D

var instance_id := ""
var item_id := ""
var count := 1
var display_name := ""
var _base_y := 0.0
var _time := 0.0


func setup(id: String, type: String, amount: int, label: String) -> void:
	instance_id = id
	item_id = type
	count = amount
	display_name = label
	position.y += 0.25
	_base_y = position.y
	_build()


func _build() -> void:
	var color := Color("b7a476")
	if item_id.contains("ammo"): color = Color("8b9b61")
	elif item_id in ["medkit", "bandage"]: color = Color("d8d5c5")
	elif item_id in ["fruit", "raw_meat", "cooked_meat"]: color = Color("a85242")
	elif item_id in ["water"]: color = Color("5b9db5")
	var mat := MeshTools.material(color, 0.55, 0.1)
	if item_id in ["pistol", "rifle", "shotgun"]:
		MeshTools.box(self, Vector3(0.16, 0.22, 0.55 if item_id == "pistol" else 1.0), Vector3.ZERO, MeshTools.material(Color("363d40"), 0.25, 0.65))
		MeshTools.box(self, Vector3(0.10, 0.32, 0.13), Vector3(0, -0.2, 0.12), MeshTools.material(Color("5a3c28"), 0.7))
	elif item_id in ["knife", "machete"]:
		var blade := MeshTools.box(self, Vector3(0.05, 0.55, 0.14), Vector3(0, 0.18, 0), MeshTools.material(Color("b8c0bd"), 0.25, 0.75))
		blade.rotation.z = -0.35
		MeshTools.box(self, Vector3(0.08, 0.24, 0.1), Vector3(-0.08, -0.16, 0), MeshTools.material(Color("3e3024"), 0.75))
	elif item_id in ["raw_meat", "cooked_meat", "fruit"]:
		MeshTools.sphere(self, 0.24, Vector3.ZERO, mat, Vector3(1.2, 0.65, 0.9))
	elif item_id == "water":
		MeshTools.cylinder(self, 0.12, 0.42, Vector3.ZERO, mat, 12)
	else:
		MeshTools.box(self, Vector3(0.4, 0.28, 0.32), Vector3.ZERO, mat)
		if item_id in ["medkit", "bandage"]:
			MeshTools.box(self, Vector3(0.22, 0.04, 0.06), Vector3(0, 0.15, 0), MeshTools.material(Color("a13d35")))
			MeshTools.box(self, Vector3(0.06, 0.04, 0.22), Vector3(0, 0.15, 0), MeshTools.material(Color("a13d35")))
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.32
	mesh.outer_radius = 0.38
	mesh.rings = 24
	mesh.ring_segments = 6
	ring.mesh = mesh
	var glow := MeshTools.material(Color("b7d6a0"))
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = glow
	ring.position.y = -0.18
	add_child(ring)


func _process(delta: float) -> void:
	_time += delta
	rotation.y += delta * 0.8
	position.y = _base_y + sin(_time * 2.2) * 0.08
