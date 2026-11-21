extends CanvasLayer
## Мобильное управление (Android/iOS): джойстик слева, свайп-камера справа,
## кнопки справа снизу. Кнопки синтезируют обычные события клавиш/мыши -
## игровые скрипты не знают о таче (изоляция платформа <-> игры).

const LOOK_SENS := 2.0
const JOY_RADIUS := 62.0

var player: CharacterBody3D
var joy_root: Control
var joy_knob: Panel
var joy_touch := -1
var look_touch := -1
var look_last := Vector2.ZERO


func _ready() -> void:
	layer = 80
	_build_joy()
	_build_buttons()


func _build_joy() -> void:
	joy_root = Control.new()
	joy_root.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	joy_root.offset_left = 26
	joy_root.offset_top = -196
	joy_root.offset_right = 186
	joy_root.offset_bottom = -36
	joy_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(joy_root)
	var base := Panel.new()
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.08, 0.1, 0.14, 0.45)
	bsb.border_color = Color(0.9, 0.72, 0.25, 0.4)
	bsb.set_border_width_all(2)
	bsb.set_corner_radius_all(80)
	base.add_theme_stylebox_override("panel", bsb)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_root.add_child(base)
	joy_knob = Panel.new()
	joy_knob.custom_minimum_size = Vector2(62, 62)
	var ksb := StyleBoxFlat.new()
	ksb.bg_color = Color(0.9, 0.72, 0.25, 0.7)
	ksb.set_corner_radius_all(31)
	joy_knob.add_theme_stylebox_override("panel", ksb)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_root.add_child(joy_knob)
	_reset_joy()


func _btn(parent: Control, text: String, pos: Vector2, size: Vector2, color: Color, on_down: Callable, on_up: Callable) -> void:
	var b := Button.new()
	b.text = text
	# pos/size - от нижнего правого угла экрана (кластер прижат к нему)
	b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = pos.x - size.x
	b.offset_right = pos.x
	b.offset_top = pos.y - size.y
	b.offset_bottom = pos.y
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(14)
	sb.border_color = Color(0, 0, 0, 0.35)
	sb.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	b.add_theme_font_size_override("font_size", 17)
	if on_down.is_valid():
		b.button_down.connect(on_down)
	if on_up.is_valid():
		b.button_up.connect(on_up)
	parent.add_child(b)


func _ev_key(code: Key, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	return ev


func _ev_mouse(pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	return ev


func _tap_key(code: Key) -> Callable:
	return func() -> void:
		Input.parse_input_event(_ev_key(code, true))
		Input.parse_input_event(_ev_key(code, false))


func _build_buttons() -> void:
	var cluster := Control.new()
	cluster.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cluster)

	_btn(cluster, "ПРЫЖОК", Vector2(-108, -100), Vector2(100, 100), Color(0.25, 0.65, 0.4, 0.6),
		func() -> void: Input.parse_input_event(_ev_key(KEY_SPACE, true)),
		func() -> void: Input.parse_input_event(_ev_key(KEY_SPACE, false)))
	_btn(cluster, "ОГОНЬ", Vector2(-220, -100), Vector2(100, 100), Color(0.75, 0.25, 0.2, 0.6),
		func() -> void: Input.parse_input_event(_ev_mouse(true)),
		func() -> void: Input.parse_input_event(_ev_mouse(false)))
	_btn(cluster, "E", Vector2(-108, -204), Vector2(66, 66), Color(0.22, 0.5, 0.8, 0.6),
		_tap_key(KEY_E), Callable())
	_btn(cluster, "V", Vector2(-182, -204), Vector2(66, 66), Color(0.55, 0.35, 0.75, 0.6),
		_tap_key(KEY_V), Callable())
	_btn(cluster, "R", Vector2(-256, -204), Vector2(66, 66), Color(0.3, 0.6, 0.65, 0.6),
		_tap_key(KEY_R), Callable())
	_btn(cluster, "F", Vector2(-330, -204), Vector2(66, 66), Color(0.75, 0.5, 0.2, 0.6),
		_tap_key(KEY_F), Callable())
	for i in 4:
		_btn(cluster, str(i + 1), Vector2(-108 - i * 48, -256), Vector2(44, 44), Color(0.16, 0.19, 0.26, 0.7),
			_tap_key(KEY_1 + i as Key), Callable())


func _reset_joy() -> void:
	if player and is_instance_valid(player):
		player.touch_move = Vector2.ZERO
	if joy_knob:
		joy_knob.position = Vector2(46, 46)


func _in_joy(pos: Vector2) -> bool:
	return joy_root.get_global_rect().has_point(pos)


func _unhandled_input(event: InputEvent) -> void:
	if player == null or not is_instance_valid(player) or Game.is_ui_blocked():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _in_joy(event.position):
				joy_touch = event.index
			elif look_touch == -1:
				look_touch = event.index
				look_last = event.position
		else:
			if event.index == joy_touch:
				joy_touch = -1
				_reset_joy()
			elif event.index == look_touch:
				look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == joy_touch:
			var center: Vector2 = joy_root.get_global_rect().get_center()
			var delta: Vector2 = event.position - center
			if delta.length() > JOY_RADIUS:
				delta = delta.normalized() * JOY_RADIUS
			joy_knob.position = Vector2(62, 62) * 0.5 + delta - Vector2(31, 31)
			player.touch_move = (delta / JOY_RADIUS).limit_length(1.0)
		elif event.index == look_touch:
			player.apply_look((event.position - look_last) * LOOK_SENS)
			look_last = event.position
