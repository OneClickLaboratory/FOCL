extends CanvasLayer
## Внутриигровой чат: Enter или T - открыть, Enter - отправить, Esc - закрыть.
## Сообщения ботов/системы приходят через Game.add_chat(..., kind).

const MAX_VISIBLE := 6

var open := false
var log_box: VBoxContainer
var input: LineEdit


func _ready() -> void:
	layer = 30
	Game.chat_added.connect(_on_chat_added)

	log_box = VBoxContainer.new()
	log_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	log_box.offset_left = 16
	log_box.offset_right = -420
	log_box.offset_top = -170
	log_box.offset_bottom = -42
	log_box.alignment = BoxContainer.ALIGNMENT_END
	add_child(log_box)

	input = LineEdit.new()
	input.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	input.offset_left = 16
	input.offset_right = -420
	input.offset_top = -38
	input.offset_bottom = -10
	input.placeholder_text = "Сообщение (Enter - отправить, Esc - закрыть)"
	input.visible = false
	input.text_submitted.connect(_on_submit)
	add_child(input)

	for m in Game.chat_log:
		_add_line(m["nick"], m["text"], m["kind"])


func _on_chat_added(nick: String, text: String, kind: String) -> void:
	_add_line(nick, text, kind)


func _add_line(nick: String, text: String, kind: String) -> void:
	var l := Label.new()
	match kind:
		"system":
			l.text = "⚙ %s" % text
			l.modulate = Color(0.6, 0.9, 0.6)
		"bot":
			l.text = "%s: %s" % [nick, text]
			l.modulate = Color(0.75, 0.85, 1.0)
		_:
			l.text = "%s: %s" % [nick, text]
			l.modulate = Color(1, 1, 1, 0.9)
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	log_box.add_child(l)
	while log_box.get_child_count() > MAX_VISIBLE:
		log_box.get_child(0).queue_free()


func _open_chat() -> void:
	if Game.is_ui_blocked():
		return
	open = true
	Game.chat_open = true
	input.visible = true
	input.grab_focus()


func _close_chat() -> void:
	open = false
	Game.chat_open = false
	input.visible = false
	input.release_focus()


func _on_submit(text: String) -> void:
	if text.strip_edges() != "":
		Game.add_chat(Game.username, text.strip_edges())
	_close_chat()


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.physical_keycode == KEY_ENTER or k.physical_keycode == KEY_KP_ENTER or k.physical_keycode == KEY_T:
		if open:
			if k.physical_keycode != KEY_ENTER and k.physical_keycode != KEY_KP_ENTER:
				return  # буква T внутри сообщения
			_close_chat()
		else:
			_open_chat()
		get_viewport().set_input_as_handled()
	elif k.physical_keycode == KEY_ESCAPE and open:
		_close_chat()
		get_viewport().set_input_as_handled()
