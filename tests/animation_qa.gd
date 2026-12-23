extends SceneTree
## Foot-slip regression: moves each character at real gameplay speeds and checks that a planted
## foot stays (almost) still in world space instead of skating over the ground.

const CASES := [
	["male", 0.8], ["male", 1.8], ["male", 3.4], ["male", 5.5], ["female", 3.4],
	["witch", 1.6], ["zombie", 1.35], ["vampire", 3.2], ["vampire", 4.2],
	["zombie_thin", 0.95], ["zombie_thin", 3.4], ["deer", 0.7], ["deer", 3.4], ["rabbit", 4.4], ["boar", 2.9],
]
const DT := 1.0 / 60.0

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	for case in CASES:
		var ratio: float = await _slip(str(case[0]), float(case[1]))
		check(ratio < 0.3, "%s at %.1f m/s keeps planted feet (slip %.2f)" % [case[0], case[1], ratio])
	await _action_survives_locomotion()
	await _stance_checks()
	await _animal_ground_checks()
	print("ANIMATION_QA checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


func _animal_ground_checks() -> void:
	for species in ["deer", "boar", "rabbit"]:
		var visual := CharacterVisual.new()
		root.add_child(visual)
		visual.build(species)
		for i in 12:
			visual.global_position += Vector3(0, 0, -1.2 * DT)
			visual.locomotion(false, DT)
			await process_frame
		visual.global_position = Vector3.ZERO
		await process_frame
		var skeleton := _skeleton(visual)
		var lowest := INF
		var highest := -INF
		for i in skeleton.get_bone_count():
			var bone := skeleton.get_bone_name(i).to_lower()
			if bone.begins_with("ik") or bone.begins_with("control") or bone == "root" or bone == "main":
				continue
			var y := (skeleton.global_transform * skeleton.get_bone_global_pose(i).origin).y
			lowest = minf(lowest, y)
			highest = maxf(highest, y)
		check(lowest >= -0.05 and lowest <= 0.25, "%s feet stay grounded instead of buried or floating (lowest %.3f)" % [species, lowest])
		check(highest > 0.3 and highest < 1.8, "%s stands at plausible height above floor (top %.3f)" % [species, highest])
		if species == "boar":
			var nose := skeleton.find_bone("nose")
			var tail := skeleton.find_bone("tail")
			if nose >= 0 and tail >= 0:
				var nose_z := (skeleton.global_transform * skeleton.get_bone_global_pose(nose).origin).z
				var tail_z := (skeleton.global_transform * skeleton.get_bone_global_pose(tail).origin).z
				check(nose_z < tail_z, "boar faces forward along -Z (nose %.2f, tail %.2f)" % [nose_z, tail_z])
		visual.queue_free()


func check(value: bool, name: String) -> void:
	checks += 1
	print("PASS " if value else "FAIL ", name)
	if not value: failures.append(name)


func _slip(kind: String, speed: float) -> float:
	var visual := CharacterVisual.new()
	root.add_child(visual)
	visual.build(kind)
	var feet := _feet(visual)
	if feet.is_empty(): print("NO FEET ", kind)
	var tracks: Array = []
	for f in feet: tracks.append([])
	var times: Array = []
	for i in 240:
		await process_frame
		var dt := clampf(root.get_process_delta_time(), 0.001, 0.1)
		visual.global_position += Vector3(0, 0, -speed * dt)  # -Z is forward
		visual.locomotion(false, dt)
		if i >= 60:  # let blends and smoothing settle
			times.append(dt)
			for k in feet.size(): tracks[k].append(_point(feet[k]))
	visual.queue_free()
	return _stance_slip(tracks, times, speed, feet.size() > 0 and int(feet[0][1]) < 0)


## Stance = the part of the stride where a ground-contact foot sweeps backwards relative to the body;
## its backward speed must match the body speed, otherwise the foot skates (too slow, too fast or frozen).
## Skinned feet plant flat, so their low-point speed is used. Rigid pendulum limbs (Kenney) pass the
## low point at peak speed (pi/2 of the mean), so for them the mean over the whole sweep is used.
static func _stance_slip(tracks: Array, times: Array, speed: float, pendulum: bool) -> float:
	var floor_y := INF
	for track in tracks:
		for p in track: floor_y = minf(floor_y, p.y)
	var sweeps: Array = []
	var distance := 0.0
	var duration := 0.0
	for track in tracks:
		var heights: Array = track.map(func(p: Vector3): return p.y)
		var low: float = heights.min()
		var high: float = heights.max()
		if low > floor_y + 0.08: continue  # not a ground-contact limb
		for i in track.size() - 1:
			var a: Vector3 = track[i]
			var b: Vector3 = track[i + 1]
			var dt := float(times[i + 1])
			var back := (b.z - a.z) / dt + speed  # foot speed relative to the body, +Z = backwards
			if back <= 0.0: continue
			distance += back * dt
			duration += dt
			if a.y <= low + (high - low) * 0.35 + 0.004: sweeps.append(back)
	if pendulum:
		return 1.0 if duration < 0.1 else absf(distance / duration - speed) / speed
	if sweeps.size() < 6: return 1.0
	sweeps.sort()
	return absf(float(sweeps[sweeps.size() / 2]) - speed) / speed


func _action_survives_locomotion() -> void:
	var visual := CharacterVisual.new()
	root.add_child(visual)
	visual.build("male")
	for i in 5:
		visual.global_position += Vector3(0, 0, -3.4 * DT)
		visual.locomotion(false, DT)
		await process_frame
	visual.action("shoot")
	for i in 10:
		visual.global_position += Vector3(0, 0, -3.4 * DT)
		visual.locomotion(false, DT)
		await process_frame
	check(visual.tree.get("parameters/Upper/active"), "shooting while running layers the arms")
	check(visual.current == "Running_A", "legs keep running while shooting")
	visual.action("death")
	check(visual.dead and not visual.tree.active, "death pose holds")
	visual.revive()
	check(not visual.dead and visual.tree.active, "respawn restores locomotion")
	visual.queue_free()


func _stance_checks() -> void:
	var visual := CharacterVisual.new()
	root.add_child(visual)
	visual.build("male")
	visual.set_stance(true, false, 1.0)
	check(absf(visual.scale.y - 1.0) < 0.01, "crouch does not scale the model")
	check(visual.stance_name() == "crouch", "crouch pose is active")
	check(visual._stance != null and visual._stance._upper.size() == 2 and visual._stance._lower.size() == 2, "crouch can bend both legs")
	await process_frame
	await process_frame
	var skeleton := _skeleton(visual)
	var knee: int = visual._stance._upper[0]
	var bend := _override_angle(skeleton, knee)
	for i in 20:
		await process_frame
	var later := _override_angle(skeleton, knee)
	check(bend > 0.8 and bend < 2.4, "crouch bends the leg once (%.2f rad)" % bend)
	check(absf(later - bend) < 0.2, "crouch pose does not spin (delta %.2f)" % absf(later - bend))
	visual.set_stance(false, true, 1.0)
	check(visual.stance_name() == "prone", "prone stance is active")
	check(visual.facing.rotation.x > 1.0 and absf(visual.facing.rotation.z) < 0.05, "prone lies face-down instead of sideways")
	check(absf(visual.scale.y - 1.0) < 0.01, "prone does not scale the model")
	visual.position = Vector3.ZERO
	for i in 12:
		visual.set_stance(false, true, 1.0 / 60.0)
		await process_frame
	var lowest := INF
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i).to_lower()
		if bone.begins_with("ik") or bone.begins_with("control") or "kneeik" in bone:
			continue
		lowest = minf(lowest, (skeleton.global_transform * skeleton.get_bone_global_pose(i).origin).y)
	check(lowest > -0.08, "prone bones stay above the floor (lowest %.3f)" % lowest)
	# Flashlight stays in left hand and swings naturally with arm motion.
	visual.set_stance(false, false, 1.0)
	var light := SpotLight3D.new()
	visual.attach_flashlight(light)
	check(visual.flashlight_model.get_parent().name.to_lower().begins_with("handslot"), "flashlight stays in left hand when off")
	visual.set_flashlight(true)
	check(visual.flashlight_model.get_parent().name.to_lower().begins_with("handslot"), "flashlight stays in left hand when on")
	var hand_start := visual.flashlight_model.global_position
	var basis_start := visual.flashlight_model.global_basis.z
	for i in 24:
		visual.global_position += Vector3(0, 0, -2.5 * DT)
		visual.locomotion(false, DT)
		await process_frame
	var basis_moved := visual.flashlight_model.global_basis.z.angle_to(basis_start)
	check(visual.flashlight_model.global_position.distance_to(hand_start) > 0.3 and basis_moved > 0.15, "flashlight moves naturally with arm swing (rot %.2f rad)" % basis_moved)
	visual.queue_free()


func _feet(visual: CharacterVisual) -> Array:
	var out: Array = []
	var skeleton := _skeleton(visual)
	if skeleton:
		for i in skeleton.get_bone_count():
			var bone := skeleton.get_bone_name(i).to_lower()
			if bone.begins_with("ik") or bone.begins_with("control"): continue
			if bone in ["foot.l", "foot.r"] or "paw" in bone or bone.ends_with(".002"):
				out.append([skeleton, i])
	if out.is_empty():
		for node in visual.find_children("*", "MeshInstance3D", true, false):
			var name := node.name.to_lower()
			if "leg" in name or "foot" in name: out.append([node, -1])
	return out


func _point(foot: Array) -> Vector3:
	if foot[1] >= 0:
		var skeleton: Skeleton3D = foot[0]
		return skeleton.global_transform * skeleton.get_bone_global_pose(foot[1]).origin
	var mesh: MeshInstance3D = foot[0]
	var box: AABB = mesh.get_aabb()
	return mesh.global_transform * (box.position + Vector3(box.size.x * 0.5, 0.0, box.size.z * 0.5))


func _override_angle(skeleton: Skeleton3D, idx: int) -> float:
	var base := skeleton.get_bone_global_pose_no_override(idx).basis
	var posed := skeleton.get_bone_global_pose(idx).basis
	return (base.inverse() * posed).get_euler().length()


func _skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D: return node
	for child in node.get_children():
		var found := _skeleton(child)
		if found: return found
	return null
