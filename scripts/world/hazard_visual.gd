extends Node3D

var remaining := 3.8


func _ready() -> void:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 2.9
	mesh.outer_radius = 3.2
	mesh.rings = 40
	mesh.ring_segments = 8
	ring.mesh = mesh
	var material := MeshTools.material(Color(0.65, 0.16, 0.75, 0.75))
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = Color("a73bd0")
	material.emission_energy_multiplier = 2.0
	ring.material_override = material
	add_child(ring)
	var light := OmniLight3D.new()
	light.light_color = Color("b64ae2")
	light.omni_range = 6
	light.light_energy = 1.5
	add_child(light)


func _process(delta: float) -> void:
	remaining -= delta
	rotation.y += delta * 0.8
	scale = Vector3.ONE * (0.85 + sin(remaining * 9.0) * 0.06)
	if remaining <= 0.0: queue_free()
