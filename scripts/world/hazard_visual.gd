extends Node3D

var remaining := 3.8
var ground_normal := Vector3.UP
var _ring: MeshInstance3D


func _ready() -> void:
	_ring = MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 2.9
	mesh.outer_radius = 3.2
	mesh.rings = 40
	mesh.ring_segments = 8
	_ring.mesh = mesh
	var material := MeshTools.material(Color(0.65, 0.16, 0.75, 0.75))
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = Color("a73bd0")
	material.emission_energy_multiplier = 2.0
	_ring.material_override = material
	add_child(_ring)
	if ground_normal.length_squared() > 0.1:
		var up := ground_normal.normalized()
		if absf(up.dot(Vector3.UP)) < 0.9999:
			var axis := Vector3.UP.cross(up).normalized()
			var angle := acos(clampf(Vector3.UP.dot(up), -1.0, 1.0))
			basis = Basis(axis, angle)
	var light := OmniLight3D.new()
	light.light_color = Color("b64ae2")
	light.omni_range = 6
	light.light_energy = 1.5
	add_child(light)


func _process(delta: float) -> void:
	remaining -= delta
	if _ring:
		_ring.rotation.y += delta * 0.8
	scale = Vector3.ONE * (0.85 + sin(remaining * 9.0) * 0.06)
	if remaining <= 0.0: queue_free()
