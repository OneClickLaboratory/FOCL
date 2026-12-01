extends CanvasLayer
## Админ-панель (F10, только для is_admin): вкладки слева -
## Персонаж / Полёты / Админ / Мир / Сервер. Все действия - через платформенные api.

const UITheme := preload("res://scripts/ui_theme.gd")
const Payouts := preload("res://scripts/payouts.gd")

var root: Control
var sidebar: VBoxContainer
var content: VBoxContainer
var tab := "character"
var status: Label

const TABS := [
	["character", "🧍 Персонаж"],
	["flight", "🚀 Полёты"],
	["admin", "🛡 Админ"],
	["world", "🌍 Мир"],
	["server", "🌐 Сервер"],
]


func _ready() -> void:
	layer = 90
	visible = false
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.85)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 24
	row.offset_top = 24
	row.offset_right = -24
	row.offset_bottom = -24
	row.add_theme_constant_override("separation", 16)
	root.add_child(row)

	# сайдбар вкладок слева
	sidebar = VBoxContainer.new()
	sidebar.custom_minimum_size = Vector2(230, 0)
	sidebar.add_theme_constant_override("separation", 6)
	row.add_child(sidebar)
	var logo := Label.new()
	logo.text = "⚙ ADMIN FOCL"
	UITheme.title(logo)
	sidebar.add_child(logo)
	for t in TABS:
		var b := Button.new()
		b.text = t[1]
		b.custom_minimum_size = Vector2(0, 46)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("tab", t[0])
		b.pressed.connect(_switch.bind(t[0]))
		UITheme.dark_button(b)
		sidebar.add_child(b)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(sp)
	var close := Button.new()
	close.text = "Закрыть (F10)"
	close.pressed.connect(close_panel)
	UITheme.gold_button(close)
	sidebar.add_child(close)

	# контент справа
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UITheme.panel())
	row.add_child(card)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	card.add_child(content)


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.physical_keycode != KEY_F10:
		return
	if not Game.is_admin:
		return
	visible = not visible
	Game.admin_open = visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if visible:
		_switch("character")
	get_viewport().set_input_as_handled()


var player: CharacterBody3D


func _switch(tab_id: String) -> void:
	tab = tab_id
	for c in content.get_children():
		c.queue_free()
	var title := Label.new()
	for t in TABS:
		if t[0] == tab_id:
			title.text = str(t[1])
	UITheme.title(title)
	content.add_child(title)
	match tab_id:
		"character":
			_tab_character()
		"flight":
			_tab_flight()
		"admin":
			_tab_admin()
		"world":
			_tab_world()
		"server":
			_tab_server()


func _status(text: String) -> void:
	status.text = text


func _btn(text: String, cb: Callable, gold := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(func() -> void:
		cb.call()
		_status(text + " — готово"))
	if gold:
		UITheme.gold_button(b)
	else:
		UITheme.dark_button(b)
	content.add_child(b)
	return b


func _row_slider(label_text: String, value: float, mn: float, mx: float, setter: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	content.add_child(row)
	var l := Label.new()
	l.text = "%s: %.2f" % [label_text, value]
	l.custom_minimum_size = Vector2(210, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = 0.05
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(func(v: float) -> void:
		setter.call(v)
		l.text = "%s: %.2f" % [label_text, v])
	row.add_child(s)


func _player() -> Node:
	return get_tree().get_first_node_in_group("player")


# ---------- вкладки ----------
func _tab_character() -> void:
	var p = _player()
	status = Label.new()
	content.add_child(status)
	if p == null:
		status.text = "Игрока нет (меню)"
		return
	var hp_l := Label.new()
	hp_l.text = "HP: %d / %d" % [p.hp, p.max_hp]
	content.add_child(hp_l)
	_btn("💚 Лечить полностью", func() -> void: p.heal(9999.0), true)
	_btn("💥 Нанести 25 урона", func() -> void: p.hurt(25.0))
	_row_slider("Скорость (x)", p.speed_mult, 0.3, 5.0, func(v: float) -> void: p.speed_mult = v)
	_row_slider("Прыжок (x)", p.jump_mult, 0.3, 4.0, func(v: float) -> void: p.jump_mult = v)
	_row_slider("Макс. HP", p.max_hp, 20.0, 1000.0, func(v: float) -> void: p.set_max_hp(v))
	_btn("🎽 Выдать весь шмот и надеть", func() -> void:
		var hat := ""
		for item in Game.shop_catalog():
			if not Game.owned.has(item["id"]):
				Game.owned.append(item["id"])
			if item["slot"] != "body":
				Game.equipped_cos[item["slot"]] = item["id"]
			else:
				hat = item["id"]
		if hat != "":
			Game.equipped = hat
		p.rebuild_model(), true)
	_btn("🎒 Выдать 5 аптечек", func() -> void:
		Game.define_item({"id": "medkit", "name": "Аптечка", "color": Color(0.9, 0.25, 0.25)})
		p.inventory_add("medkit", 5))


func _tab_flight() -> void:
	var p = _player()
	status = Label.new()
	content.add_child(status)
	if p == null:
		status.text = "Игрока нет"
		return
	_btn("🚀 Полёт: вкл/выкл", func() -> void: p.set_flying(not p.flying), true)
	_row_slider("Скорость полёта", p.FLY_SPEED, 5.0, 40.0, func(v: float) -> void: p.FLY_SPEED = v)
	_btn("🪂 Джетпак: вкл/выкл", func() -> void:
		p.jetpack_enabled = not p.jetpack_enabled
		p.jetpack_fuel = p.JETPACK_FUEL_MAX)
	_btn("🪶 Невесомость (гравитация 0)", func() -> void:
		p.gravity_zero = not p.gravity_zero)
	_btn("⬇ Телепорт на спавн", func() -> void: p.position = p.spawn_position + Vector3(0, 1, 0))


func _tab_admin() -> void:
	status = Label.new()
	content.add_child(status)
	var bans := Anticheat._bans_read().get("bans", {})
	if bans.is_empty():
		var l := Label.new()
		l.text = "Забаненных нет."
		content.add_child(l)
	for nick in bans.keys():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		content.add_child(row)
		var l := Label.new()
		l.text = "⛔ %s — %s" % [nick, bans[nick].get("reason", "")]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var ub := Button.new()
		ub.text = "Разбанить"
		ub.pressed.connect(func() -> void:
			Anticheat.unban_all_local()
			_switch("admin"))
		UITheme.dark_button(ub)
		row.add_child(ub)
	var inp := LineEdit.new()
	inp.placeholder_text = "Ник для бана"
	content.add_child(inp)
	_btn("⛔ Забанить по нику", func() -> void: Anticheat.ban(inp.text, "Админ-панель"), true)
	_btn("🪙 Выдать 1000 Focls", func() -> void:
		Game.focls += 1000
		Game.focls_changed.emit(Game.focls), true)
	_btn("🔨 Ban-hammer (клавиша P)", func() -> void:
		var p = _player()
		if p:
			p._toggle_hammer())


func _tab_world() -> void:
	status = Label.new()
	content.add_child(status)
	_btn("⏩ Ускорить время x4", func() -> void: Engine.time_scale = 4.0, true)
	_btn("⏱ Обычное время", func() -> void: Engine.time_scale = 1.0)
	_btn("🌗 Полдень", func() -> void: Game.set_time(12.0))
	_btn("🌙 Ночь", func() -> void: Game.set_time(23.0))


func _tab_server() -> void:
	var stat := Label.new()
	stat.text = "Устройство ввода: %s\nИгр с сервера: %d\nШмота из студии: %d\nWatchdog: %s" % [
		Game.input_device, Game.server_games.size(),
		Game.studio_cosmetics.size(),
		"работает" if FileAccess.file_exists("user://ac_watchdog.json") else "не запущен",
	]
	content.add_child(stat)
	_btn("🔄 Обновить каталог с сервера", func() -> void:
		Game.refresh_server_games()
		_switch("server"), true)
	var bal := Payouts.balance(Game.username)
	var l := Label.new()
	l.text = "Твой роялти-баланс: %d Focls" % bal
	content.add_child(l)


func close_panel() -> void:
	visible = false
	Game.admin_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
