extends Node3D


func _ready() -> void:
	if "--showcase" in OS.get_cmdline_user_args():
		var scene: Node3D = load("res://scripts/qa/visual_showcase.gd").new()
		add_child(scene)
		return
	var scene: Node3D = load("res://scripts/core/game_app.gd").new()
	add_child(scene)
