class_name VehicleActor
extends Node3D

signal impacted(vehicle: VehicleActor, target: Node, damage: float)

var entity_id := ""
var direction := 1
var speed := 20.0
var variant := 0
var is_authority := true
var headlights: Array[SpotLight3D] = []
var wheels: Array[MeshInstance3D] = []
var hit_targets: Dictionary = {}
var stopped := false
var _careful := false
var _body: StandardMaterial3D


func setup(id: String, lane: int, model_variant: int, seed_value: int) -> void:
	entity_id = id
	direction = lane
	variant = model_variant
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_careful = rng.randf() < 0.38
	_build_visual()


func _build_visual() -> void:
	var colors := [Color("56313a"), Color("294b57"), Color("595b4c")]
	_body = MeshTools.material(colors[variant % colors.size()], 0.32, 0.35)
	var metal := MeshTools.material(Color("151b1e"), 0.25, 0.65)
	var glass := MeshTools.material(Color("263e49"), 0.12, 0.55)
	var tire := MeshTools.material(Color("111313"), 0.92)
	var length := 4.4 if variant != 2 else 5.2
	MeshTools.box(self, Vector3(1.85, 0.55, length), Vector3(0, 0.62, 0), _body)
	var cabin := MeshTools.box(self, Vector3(1.62, 0.68, 2.2 if variant != 1 else 1.7), Vector3(0, 1.17, 0.25), glass)
	cabin.scale = Vector3(0.94, 1, 1)
	MeshTools.box(self, Vector3(1.92, 0.15, 0.25), Vector3(0, 0.43, -length * 0.5), metal)
	MeshTools.box(self, Vector3(1.92, 0.15, 0.25), Vector3(0, 0.43, length * 0.5), metal)
	for x in [-0.91, 0.91]:
		for z in [-length * 0.32, length * 0.32]:
			var wheel := MeshTools.cylinder(self, 0.34, 0.22, Vector3(x, 0.38, z), tire, 16)
			wheel.rotation.z = PI * 0.5
			wheels.append(wheel)
	var lamp_mat := MeshTools.material(Color("fff0bd"), 0.25)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color("ffe2a1")
	lamp_mat.emission_energy_multiplier = 3.0
	for x in [-0.62, 0.62]:
		MeshTools.box(self, Vector3(0.32, 0.19, 0.08), Vector3(x, 0.7, -length * 0.5 - 0.03), lamp_mat)
		var light := SpotLight3D.new()
		light.position = Vector3(x, 0.72, -length * 0.5)
		light.rotation.x = -0.08
		light.spot_range = 35
		light.spot_angle = 42
		light.light_energy = 2.8
		add_child(light)
		headlights.append(light)
	var tail := MeshTools.material(Color("7c1616"), 0.3)
	tail.emission_enabled = true
	tail.emission = Color("d82d22")
	for x in [-0.65, 0.65]:
		MeshTools.box(self, Vector3(0.28, 0.17, 0.08), Vector3(x, 0.7, length * 0.5), tail)
	rotation.y = 0 if direction < 0 else PI
	var engine := AudioStreamPlayer3D.new()
	var stream := load("res://assets/audio/engine.wav").duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	engine.stream = stream
	engine.bus = "SFX"
	engine.volume_db = -13
	engine.max_distance = 48
	engine.unit_size = 8
	add_child(engine)
	engine.play()


func _physics_process(delta: float) -> void:
	if not is_authority or stopped:
		return
	var actual_speed := speed
	if _careful:
		var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, global_position + Vector3.UP + -global_basis.z * 13.0, 1 | 2 | 4 | 8)
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty(): actual_speed *= 0.25
	global_position.z += direction * actual_speed * delta
	for wheel in wheels:
		wheel.rotate_x(actual_speed * delta / 0.34)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.75, 1.25, 4.2 if variant != 2 else 5.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(global_basis, global_position + Vector3.UP * 0.75)
	query.collision_mask = 2 | 4 | 8
	var hits := get_world_3d().direct_space_state.intersect_shape(query, 16)
	for hit in hits:
		var target: Node = hit.get("collider")
		if target == null or hit_targets.has(target.get_instance_id()): continue
		hit_targets[target.get_instance_id()] = true
		var damage := clampf((actual_speed - 5.0) * 6.5, 0.0, 140.0)
		if damage > 0.0: impacted.emit(self, target, damage)


func _exit_tree() -> void:
	for child in get_children():
		if child is AudioStreamPlayer3D:
			child.stop()
			child.stream = null


func set_night(night: bool) -> void:
	for light in headlights:
		light.visible = night


func snapshot() -> Dictionary:
	return {"id": entity_id, "position": [global_position.x, global_position.y, global_position.z], "direction": direction, "speed": speed, "variant": variant}
