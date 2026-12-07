extends Node3D

const Visual := preload("res://scripts/visuals/character_visual.gd")
var capture_path := ""


func _ready() -> void:
	_build_environment()
	var kinds := ["male", "female", "zombie", "zombie_thin", "vampire", "witch", "werewolf"]
	for i in kinds.size():
		var visual := Visual.new()
		add_child(visual)
		visual.position = Vector3((i - 3) * 2.15, 0.0, 0.0)
		visual.build(kinds[i])
		visual.locomotion(0.0, false, 0.0)
		_label(kinds[i], visual.position)
	for i in 9:
		var tree := load("res://assets/models/kenney/pine.glb").instantiate() as Node3D
		add_child(tree)
		tree.position = Vector3((i - 4) * 3.1, 0, -4.5 - absf(i - 4) * 0.15)
		tree.scale = Vector3.ONE * 2.6
		tree.rotation.y = i * 0.63
		_apply_tree_material(tree)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
	if capture_path != "":
		_capture.call_deferred()


func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("182a31")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a8c3cb")
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	add_child(world)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 24)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("25372b")
	mat.roughness = 0.95
	ground.material_override = mat
	add_child(ground)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -28, 0)
	key.light_color = Color("ffe1b0")
	key.light_energy = 1.35
	key.shadow_enabled = true
	add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 4, 4)
	fill.omni_range = 18
	fill.light_energy = 2.0
	fill.light_color = Color("a8d4ff")
	add_child(fill)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 4.2, 13.5)
	camera.look_at(Vector3(0, 1.0, 0))
	camera.fov = 48
	camera.current = true


func _label(text: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.text = text.to_upper()
	label.font_size = 48
	label.pixel_size = 0.004
	label.modulate = Color("eee8d5")
	label.outline_modulate = Color("101615")
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos + Vector3(0, 2.65, 0)
	add_child(label)


func _apply_tree_material(node: Node) -> void:
	if node is MeshInstance3D:
		node.material_override = MeshTools.textured(load("res://assets/models/kenney/Textures/colormap.png"))
	for child in node.get_children(): _apply_tree_material(child)


func _capture() -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(capture_path)
	print("VISUAL_CAPTURE ", capture_path, " error=", err, " size=", image.get_size())
	get_tree().quit(err)
