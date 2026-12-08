extends SceneTree
## Measures the ground speed implied by each locomotion clip: while a foot is planted it
## slides backwards (relative to the body) exactly as fast as the body must move forward.
const CLIPS := {
	"male": ["Walking_A", "Running_A", "Running_B", "Walking_Backwards", "Running_Strafe_Left", "Running_Strafe_Right"], "female": ["Walking_A", "Running_A"], "witch": ["Walking_A", "Running_A", "Running_B", "Walking_Backwards", "Running_Strafe_Left", "Running_Strafe_Right"],
	"zombie": ["walk", "sprint"], "vampire": ["walk", "sprint"], "zombie_thin": ["walk", "run"],
	"deer": ["walk"], "rabbit": ["run"], "boar": ["walk"],
}
func _initialize() -> void:
	await process_frame
	for kind in CLIPS:
		var v := CharacterVisual.new()
		root.add_child(v)
		v.build(kind)
		var feet := _feet(v)
		for clip in CLIPS[kind]:
			if not v.player or not v.player.has_animation(clip):
				print(kind, " ", clip, " missing"); continue
			var anim := v.player.get_animation(clip)
			v.player.play(clip); v.player.speed_scale = 1.0
			var n := 240
			var dt := anim.length / n
			var tracks := []
			for f in feet: tracks.append([])
			for i in n + 1:
				v.player.seek(i * dt, true)
				for k in feet.size():
					tracks[k].append(_point(v, feet[k]))
			var speeds := []
			for k in feet.size():
				var ys: Array = tracks[k].map(func(p): return p.y)
				var lo: float = ys.min()
				var hi: float = ys.max()
				for i in n:
					var a: Vector3 = tracks[k][i]; var b: Vector3 = tracks[k][i + 1]
					if a.y <= lo + maxf((hi - lo) * 0.12, 0.004):
						var planar := Vector2(b.x - a.x, b.z - a.z).length() / dt
						if planar > 0.05: speeds.append(planar)
			var ranges := []
			for k in feet.size():
				var zs: Array = tracks[k].map(func(p): return p.z)
				var ys2: Array = tracks[k].map(func(p): return p.y)
				ranges.append("z%.2f/y%.2f" % [zs.max() - zs.min(), ys2.max() - ys2.min()])
			print("RANGE ", kind, " ", clip, " ", ranges)
			speeds.sort()
			var median: float = speeds[speeds.size() / 2] if speeds.size() > 0 else 0.0
			print("STRIDE ", kind, " ", clip, " len=", snappedf(anim.length, 0.001), " feet=", feet.size(), " samples=", speeds.size(), " speed=", snappedf(median, 0.01))
		v.queue_free()
	quit()

func _feet(v: CharacterVisual) -> Array:
	var out := []
	var sk := _find_skeleton(v)
	if sk:
		for i in sk.get_bone_count():
			var n := sk.get_bone_name(i).to_lower()
			if n.begins_with("ik") or n.begins_with("control"): continue
			if n in ["foot.l", "foot.r", "toes.l", "toes.r", "toe.l", "toe.r"] or "paw" in n or n.ends_with(".002"):
				out.append([sk, i])
	if out.is_empty():
		for node in v.find_children("*", "Node3D", true, false):
			var n := node.name.to_lower()
			if ("leg" in n or "foot" in n) and node is Node3D: out.append([node, -1])
	return out

func _point(v: CharacterVisual, f: Array) -> Vector3:
	var p: Vector3
	if f[1] >= 0:
		var sk: Skeleton3D = f[0]
		p = sk.global_transform * sk.get_bone_global_pose(f[1]).origin
	else:
		var node: Node3D = f[0]
		if node is MeshInstance3D:
			var box: AABB = node.get_aabb()
			p = node.global_transform * (box.position + Vector3(box.size.x * 0.5, 0.0, box.size.z * 0.5))
		else:
			p = node.global_position
	return v.global_transform.affine_inverse() * p

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n
	for c in n.get_children():
		var f := _find_skeleton(c)
		if f: return f
	return null
