class_name MenuBackdrop
extends Control
## Animated night-forest backdrop for every menu screen: layered parallax art,
## drifting fog, fireflies and the occasional pair of eyes blinking in the woods.

const LAYERS := [
	["sky.jpg", 0.004], ["ridge.png", 0.008], ["trees_far.png", 0.014],
	["trees_mid.png", 0.024], ["trees_near.png", 0.04],
]
const FOG_SHADER := """
shader_type canvas_item;
uniform float speed = 0.01;
uniform float strength = 1.0;
void fragment() {
	vec4 c = texture(TEXTURE, vec2(fract(UV.x + TIME * speed), UV.y));
	COLOR = vec4(c.rgb, c.a * strength) * COLOR;
}
"""
const EYES := [Vector2(0.13, 0.74), Vector2(0.56, 0.80), Vector2(0.91, 0.70), Vector2(0.35, 0.86)]

var _layers: Array[TextureRect] = []
var _clock := 0.0
var _eyes_open: Array[float] = []
var _eyes_next: Array[float] = []
var _rng := RandomNumberGenerator.new()
var _eyes: Control
var reduce_motion := false


func _ready() -> void:
	# Under a CanvasLayer the control is sized explicitly from the visible viewport.
	set_anchors_preset(PRESET_TOP_LEFT)
	size = get_viewport().get_visible_rect().size
	get_viewport().size_changed.connect(func():
		if is_inside_tree(): size = get_viewport().get_visible_rect().size
	)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 911
	var base := ColorRect.new()
	base.color = Color("060b10")
	base.set_anchors_preset(PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	for i in LAYERS.size():
		var rect := _cover("res://assets/ui/menu/" + LAYERS[i][0])
		_layers.append(rect)
		if i == 2: _fog(0.006, 0.55, 0.48)
		if i == 3:
			_eyes = Control.new()
			_eyes.set_anchors_preset(PRESET_FULL_RECT)
			_eyes.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_eyes.draw.connect(_draw_eyes)
			add_child(_eyes)
	_fog(-0.012, 0.9, 0.6)
	_fireflies()
	var vignette := TextureRect.new()
	vignette.texture = _vignette_texture()
	vignette.set_anchors_preset(PRESET_FULL_RECT)
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)
	for i in EYES.size():
		_eyes_open.append(0.0)
		_eyes_next.append(_rng.randf_range(2.0, 9.0))


func _cover(path: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = load(path)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.set_anchors_preset(PRESET_FULL_RECT)
	# A little overscan leaves room for the parallax drift.
	rect.offset_left = -40
	rect.offset_right = 40
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect


func _fog(speed: float, height: float, strength: float) -> void:
	var fog := TextureRect.new()
	fog.texture = load("res://assets/ui/menu/fog.png")
	fog.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fog.stretch_mode = TextureRect.STRETCH_SCALE
	fog.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	fog.anchor_left = 0.0
	fog.anchor_right = 1.0
	fog.anchor_top = 1.0 - height
	fog.anchor_bottom = 1.0
	fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = FOG_SHADER
	material.shader = shader
	material.set_shader_parameter("speed", speed)
	material.set_shader_parameter("strength", strength)
	fog.material = material
	add_child(fog)


func _fireflies() -> void:
	var flies := CPUParticles2D.new()
	flies.amount = 26
	flies.lifetime = 7.0
	flies.preprocess = 7.0
	flies.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	flies.direction = Vector2(0.2, -1)
	flies.spread = 70.0
	flies.gravity = Vector2.ZERO
	flies.initial_velocity_min = 6.0
	flies.initial_velocity_max = 18.0
	flies.scale_amount_min = 0.35
	flies.scale_amount_max = 0.75
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(1, 0.9, 0.5, 0), Color(1, 0.92, 0.55, 0.9), Color(1, 0.85, 0.45, 0.3), Color(1, 0.92, 0.55, 0.85), Color(1, 0.9, 0.5, 0)])
	flies.color_ramp = ramp
	var dot := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = g
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	dot.width = 16
	dot.height = 16
	flies.texture = dot
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flies.material = additive
	add_child(flies)
	flies.set_meta("fireflies", true)
	resized.connect(func():
		flies.position = Vector2(size.x * 0.5, size.y * 0.78)
		flies.emission_rect_extents = Vector2(size.x * 0.5, size.y * 0.2)
	)
	flies.position = Vector2(size.x * 0.5, size.y * 0.78)
	flies.emission_rect_extents = Vector2(maxf(size.x, 1280) * 0.5, maxf(size.y, 720) * 0.2)


func _vignette_texture() -> Texture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.12), Color(0, 0, 0, 0.75)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.45)
	texture.fill_to = Vector2(1.15, 1.1)
	texture.width = 256
	texture.height = 256
	return texture


func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_clock += delta
	if not reduce_motion:
		for i in _layers.size():
			var amount: float = LAYERS[i][1] * 1000.0
			_layers[i].position.x = -40.0 + sin(_clock * 0.07 + i * 0.3) * amount * 0.6
	for i in EYES.size():
		_eyes_next[i] -= delta
		if _eyes_next[i] <= 0.0:
			_eyes_open[i] = 3.2 if _eyes_open[i] <= 0.0 else 0.0
			_eyes_next[i] = _rng.randf_range(5.0, 14.0) if _eyes_open[i] <= 0.0 else 3.2
		_eyes_open[i] = maxf(0.0, _eyes_open[i] - delta)
	if is_instance_valid(_eyes): _eyes.queue_redraw()


func _draw_eyes() -> void:
	for i in EYES.size():
		var left: float = _eyes_open[i]
		if left <= 0.0: continue
		var alpha := clampf(minf(3.2 - left, left) * 2.0, 0.0, 1.0)
		var blink := 1.0 if fmod(_clock * 1.3 + i, 2.2) > 0.12 else 0.15
		var p := Vector2(EYES[i].x * size.x, EYES[i].y * size.y)
		for side in [-1.0, 1.0]:
			var c := p + Vector2(side * 9.0, 0)
			_eyes.draw_circle(c, 7.0, Color(0.9, 0.1, 0.05, 0.18 * alpha))
			_eyes.draw_set_transform(c, 0.0, Vector2(1.0, blink))
			_eyes.draw_circle(Vector2.ZERO, 2.6, Color(1.0, 0.25, 0.12, 0.95 * alpha))
			_eyes.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
