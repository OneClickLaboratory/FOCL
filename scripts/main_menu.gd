extends Control
## Главное меню платформы FOCL: витрина плейсов (карточки + страницы игр
## с описанием, обложкой, онлайном и твоей статистикой), магазин скинов.
## Весь интерфейс на единой теме UITheme.

const UITheme := preload("res://scripts/ui_theme.gd")
const Payouts := preload("res://scripts/payouts.gd")

var focls_label: Label
var online_label: Label
var tab_places_btn: Button
var tab_shop_btn: Button
var pages: MarginContainer
var online_refs: Array = []
var detail_layer: CanvasLayer




func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Game.pause_open = false
	_build_header()
	_build_tabs()
	pages = MarginContainer.new()
	pages.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pages.offset_top = 124
	pages.offset_left = 16
	pages.offset_right = -16
	pages.offset_bottom = -16
	add_child(pages)
	_show_places()
	Game.focls_changed.connect(_update_focls)
	_update_focls(Game.focls)
	var timer := Timer.new()
	timer.wait_time = 5.0
	timer.autostart = true
	timer.timeout.connect(_refresh_online)
	add_child(timer)
	_refresh_online()


func _update_focls(v: int) -> void:
	focls_label.text = "🪙 %d Focls" % v


func _refresh_online() -> void:
	online_label.text = "%d игроков онлайн" % Game.total_online()
	for l in online_refs:
		if is_instance_valid(l):
			l.text = "%d онлайн" % Game.place_online(l.get_meta("pid"))


func _pulse(d: Panel) -> void:
	var tw := d.create_tween()
	tw.set_loops()
	tw.tween_property(d, "modulate:a", 0.35, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_property(d, "modulate:a", 1.0, 0.8).set_trans(Tween.TRANS_SINE)


func _chip() -> PanelContainer:
	var c := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.14, 0.19, 0.92)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	c.add_theme_stylebox_override("panel", sb)
	return c


func _chip_label(chip: PanelContainer, text: String, color := Color(1, 1, 1, 0.85)) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	chip.add_child(row)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", color)
	row.add_child(l)
	return l


# ---------- шапка ----------
func _build_header() -> void:
	var bar := Panel.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 56
	bar.add_theme_stylebox_override("panel", UITheme.header())
	add_child(bar)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 16
	row.offset_right = -16
	row.offset_top = 10
	row.offset_bottom = 10
	row.add_theme_constant_override("separation", 14)
	bar.add_child(row)

	var logo := Label.new()
	logo.text = "⚔ FOCL"
	logo.add_theme_font_size_override("font_size", 26)
	logo.add_theme_color_override("font_color", UITheme.GOLD_BRIGHT)
	row.add_child(logo)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	var online_chip := _chip()
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 8)
	online_chip.add_child(orow)
	var d := UITheme.dot(Color(0.3, 0.9, 0.45))
	_pulse(d)
	orow.add_child(d)
	online_label = Label.new()
	online_label.add_theme_font_size_override("font_size", 15)
	online_label.add_theme_color_override("font_color", UITheme.CREAM)
	orow.add_child(online_label)
	row.add_child(online_chip)

	var focls_chip := _chip()
	focls_label = _chip_label(focls_chip, "", UITheme.GOLD_BRIGHT)
	row.add_child(focls_chip)

	var donat := Button.new()
	donat.text = "＋ Донат (тест: +1000)"
	donat.pressed.connect(func() -> void:
		Game.focls += 1000
		Game.focls_changed.emit(Game.focls))
	UITheme.dark_button(donat)
	row.add_child(donat)

	var refresh := Button.new()
	refresh.text = "🔄 Игры"
	refresh.tooltip_text = "Обновить каталог игр с сервера"
	refresh.pressed.connect(func() -> void:
		Game.refresh_server_games()
		_show_places())
	UITheme.dark_button(refresh)
	row.add_child(refresh)

	var user_chip := _chip()
	_chip_label(user_chip, "👤 %s" % Game.username)
	row.add_child(user_chip)

	var friends_btn := Button.new()
	friends_btn.text = "👥 Друзья"
	friends_btn.pressed.connect(_toggle_friends)
	UITheme.dark_button(friends_btn)
	row.add_child(friends_btn)

	var settings_btn := Button.new()
	settings_btn.text = "⚙ Настройки"
	settings_btn.pressed.connect(_toggle_settings)
	UITheme.dark_button(settings_btn)
	row.add_child(settings_btn)

	var logout := Button.new()
	logout.text = "Выйти"
	logout.pressed.connect(_on_logout)
	UITheme.dark_button(logout)
	row.add_child(logout)


# ---------- вкладки ----------
func _build_tabs() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = 66
	row.offset_bottom = 116
	row.offset_left = 16
	row.offset_right = -16
	row.add_theme_constant_override("separation", 10)
	add_child(row)

	tab_places_btn = Button.new()
	tab_places_btn.text = "🎮  ПЛЕЙСЫ"
	tab_places_btn.custom_minimum_size = Vector2(190, 44)
	tab_places_btn.pressed.connect(_show_places)
	UITheme.gold_button(tab_places_btn)
	row.add_child(tab_places_btn)

	tab_shop_btn = Button.new()
	tab_shop_btn.text = "🛒  МАГАЗИН СКИНОВ"
	tab_shop_btn.custom_minimum_size = Vector2(230, 44)
	tab_shop_btn.pressed.connect(_show_shop)
	UITheme.dark_button(tab_shop_btn)
	row.add_child(tab_shop_btn)

	var hint := Label.new()
	hint.text = "Нажми на игру, чтобы открыть её страницу"
	hint.modulate = Color(1, 1, 1, 0.4)
	hint.add_theme_font_size_override("font_size", 15)
	row.add_child(hint)


func _clear_pages() -> void:
	for c in pages.get_children():
		c.queue_free()
	online_refs.clear()


func _show_places() -> void:
	_clear_pages()
	UITheme.gold_button(tab_places_btn)
	UITheme.dark_button(tab_shop_btn)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pages.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	scroll.add_child(grid)
	for p in Game.all_places():
		grid.add_child(_place_card(p))


func _show_shop() -> void:
	_clear_pages()
	UITheme.dark_button(tab_places_btn)
	UITheme.gold_button(tab_shop_btn)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pages.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	scroll.add_child(grid)
	for item in Game.shop_catalog():
		grid.add_child(_cos_card(item))


func _slot_name(slot: String) -> String:
	match slot:
		"body": return "Тело"
		"hat": return "Шляпа"
		"cape": return "Плащ"
		"glasses": return "Глаза"
	return slot


func _cos_card(item: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(230, 250)
	card.add_theme_stylebox_override("panel", UITheme.card())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)

	var swatch := PanelContainer.new()
	swatch.custom_minimum_size = Vector2(0, 60)
	swatch.add_theme_stylebox_override("panel", UITheme.card())
	var sw := ColorRect.new()
	sw.color = item["color"]
	swatch.add_child(sw)
	v.add_child(swatch)

	var name_l := Label.new()
	name_l.text = str(item["name"])
	name_l.add_theme_font_size_override("font_size", 18)
	name_l.add_theme_color_override("font_color", UITheme.CREAM)
	v.add_child(name_l)

	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	v.add_child(chips)
	var slot_chip := _chip()
	_chip_label(slot_chip, _slot_name(str(item["slot"])), UITheme.GOLD_BRIGHT)
	chips.add_child(slot_chip)
	if item.get("studio", false):
		var st_chip := _chip()
		_chip_label(st_chip, "Studio", Color(0.6, 0.85, 1.0))
		chips.add_child(st_chip)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 42)
	var id: String = item["id"]
	var slot: String = str(item["slot"])
	var price: int = item["price"]
	var worn: bool = str(Game.equipped_cos.get(slot, "")) == id
	if Game.equipped == id:
		btn.text = "Надето ✓"
		btn.disabled = true
		UITheme.dark_button(btn)
	elif worn:
		btn.text = "Снять"
		btn.pressed.connect(func() -> void:
			Game.unwear_cosmetic(slot)
			_show_shop())
		UITheme.dark_button(btn)
	elif Game.owned.has(id):
		btn.text = "Надеть"
		btn.pressed.connect(func() -> void:
			if Game.wear_cosmetic(slot, id):
				_show_shop())
		UITheme.dark_button(btn)
	else:
		btn.text = "🪙 %d" % price
		btn.disabled = Game.focls < price
		btn.pressed.connect(_on_buy.bind(id))
		UITheme.gold_button(btn)
	v.add_child(btn)
	return card


# ---------- карточка плейса ----------
func _place_card(p: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(300, 268)
	var sb := UITheme.card()
	card.add_theme_stylebox_override("panel", sb)
	card.set_meta("sb", sb)
	card.mouse_filter = Control.MOUSE_FILTER_STOP

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)

	UITheme.place_art(p["id"], v, Vector2(272, 112))

	var name_l := Label.new()
	name_l.text = str(p["name"])
	name_l.add_theme_font_size_override("font_size", 20)
	name_l.add_theme_color_override("font_color", UITheme.CREAM)
	v.add_child(name_l)

	var desc := Label.new()
	desc.text = str(p.get("genre", "FOCL Studio"))
	desc.add_theme_font_size_override("font_size", 14)
	desc.modulate = Color(1, 1, 1, 0.55)
	v.add_child(desc)

	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	v.add_child(chips)
	var online_chip := _chip()
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 7)
	online_chip.add_child(orow)
	orow.add_child(UITheme.dot(Color(0.3, 0.9, 0.45), 8))
	var ol := Label.new()
	ol.text = "%d онлайн" % Game.place_online(p["id"])
	ol.set_meta("pid", p["id"])
	ol.add_theme_font_size_override("font_size", 14)
	ol.add_theme_color_override("font_color", UITheme.CREAM)
	orow.add_child(ol)
	online_refs.append(ol)
	chips.add_child(online_chip)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)

	var open := Button.new()
	open.text = "Открыть страницу"
	open.custom_minimum_size = Vector2(0, 38)
	open.pressed.connect(_open_detail.bind(p))
	UITheme.dark_button(open)
	v.add_child(open)

	card.mouse_entered.connect(func() -> void: sb.border_color = UITheme.GOLD)
	card.mouse_exited.connect(func() -> void: sb.border_color = Color(1, 1, 1, 0.07))
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_open_detail(p))
	return card


# ---------- страница игры ----------
func _open_detail(p: Dictionary) -> void:
	if detail_layer:
		detail_layer.queue_free()
	detail_layer = CanvasLayer.new()
	detail_layer.layer = 50
	add_child(detail_layer)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			_close_detail())
	detail_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	detail_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 520)
	panel.add_theme_stylebox_override("panel", UITheme.panel())
	center.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	panel.add_child(row)

	# левая колонка - постер
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	var art_holder := PanelContainer.new()
	art_holder.custom_minimum_size = Vector2(300, 380)
	art_holder.add_theme_stylebox_override("panel", UITheme.card())
	left.add_child(art_holder)
	UITheme.place_art(p["id"], art_holder, Vector2(288, 368))
	var genre_chip := _chip()
	_chip_label(genre_chip, "🎮  %s" % p["genre"], UITheme.GOLD_BRIGHT)
	var gwrap := HBoxContainer.new()
	gwrap.add_child(genre_chip)
	left.add_child(gwrap)

	# правая колонка - информация
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	row.add_child(right)

	var title := Label.new()
	title.text = str(p["name"])
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", UITheme.GOLD_BRIGHT)
	right.add_child(title)

	var online_chip := _chip()
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 8)
	online_chip.add_child(orow)
	var d := UITheme.dot(Color(0.3, 0.9, 0.45))
	_pulse(d)
	orow.add_child(d)
	var ol := Label.new()
	ol.text = "%d игроков сейчас в игре" % Game.place_online(p["id"])
	ol.set_meta("pid", p["id"])
	ol.add_theme_font_size_override("font_size", 16)
	ol.add_theme_color_override("font_color", UITheme.CREAM)
	orow.add_child(ol)
	online_refs.append(ol)
	var owrap := HBoxContainer.new()
	owrap.add_child(online_chip)
	right.add_child(owrap)

	var desc := Label.new()
	desc.text = str(p["desc"])
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.add_theme_font_size_override("font_size", 16)
	desc.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	right.add_child(desc)

	var rec_head := Label.new()
	rec_head.text = "ТВОЯ СТАТИСТИКА"
	rec_head.add_theme_font_size_override("font_size", 15)
	rec_head.add_theme_color_override("font_color", UITheme.GOLD)
	right.add_child(rec_head)
	var recs: Array = _records_for(str(p["id"]))
	if recs.is_empty():
		var rl := Label.new()
		rl.text = "Появится после первого захода на площадку"
		rl.modulate = Color(1, 1, 1, 0.45)
		rl.add_theme_font_size_override("font_size", 14)
		right.add_child(rl)
	else:
		for r in recs:
			var rl := Label.new()
			rl.text = "•  %s: %s" % [r[0], str(r[1])]
			rl.add_theme_font_size_override("font_size", 15)
			rl.add_theme_color_override("font_color", UITheme.CREAM)
			right.add_child(rl)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	right.add_child(buttons)
	var play := Button.new()
	play.text = "▶  ИГРАТЬ"
	play.custom_minimum_size = Vector2(220, 54)
	play.pressed.connect(Game.go_to_place.bind(str(p["id"])))
	UITheme.gold_button(play, true)
	buttons.add_child(play)
	var back := Button.new()
	back.text = "Назад"
	back.custom_minimum_size = Vector2(120, 54)
	back.pressed.connect(_close_detail)
	UITheme.dark_button(back)
	buttons.add_child(back)


func _records_for(id: String) -> Array:
	match id:
		"zombies":
			return [
				["Рекорд волны", Game.place_record(id, "best_wave", 0)],
				["Всего убийств", Game.place_record(id, "total_kills", 0)],
				["Черепков собрано", Game.place_record(id, "skulls_earned", 0)],
			]
		"casino":
			return [
				["Крупный выигрыш", Game.place_record(id, "biggest_win", 0)],
				["Всего спинов", Game.place_record(id, "spins", 0)],
			]
		_:
			return []


func _close_detail() -> void:
	if detail_layer:
		detail_layer.queue_free()
		detail_layer = null


# ---------- друзья ----------
var friends_layer: CanvasLayer


func _toggle_friends() -> void:
	if friends_layer:
		friends_layer.queue_free()
		friends_layer = null
		return
	friends_layer = CanvasLayer.new()
	friends_layer.layer = 50
	add_child(friends_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			_toggle_friends())
	friends_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	friends_layer.add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460, 0)
	card.add_theme_stylebox_override("panel", UITheme.panel())
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	var title := Label.new()
	title.text = "👥 ДРУЗЬЯ"
	UITheme.title(title)
	box.add_child(title)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(list)
	_refresh_friends(list)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var inp := LineEdit.new()
	inp.placeholder_text = "Ник друга"
	inp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(inp)
	var add := Button.new()
	add.text = "＋ Добавить"
	add.custom_minimum_size = Vector2(130, 40)
	UITheme.gold_button(add)
	add.pressed.connect(func() -> void:
		if Game.add_friend(inp.text):
			_toggle_friends()
			_toggle_friends()
		else:
			inp.text = "")
	row.add_child(add)


func _refresh_friends(list: VBoxContainer) -> void:
	for c in list.get_children():
		c.queue_free()
	if Game.friends.is_empty():
		var empty := Label.new()
		empty.text = "Пока никого. Добавь друга по нику."
		empty.modulate = Color(1, 1, 1, 0.45)
		list.add_child(empty)
		return
	for nick in Game.friends:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		list.add_child(row)
		var online: bool = Game.friend_online(str(nick))
		row.add_child(UITheme.dot(Color(0.3, 0.9, 0.45) if online else Color(0.45, 0.45, 0.5), 10))
		var l := Label.new()
		l.text = "%s — %s" % [str(nick), "в сети" if online else "не в сети"]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("font_size", 16)
		row.add_child(l)
		var del := Button.new()
		del.text = "✕"
		del.custom_minimum_size = Vector2(40, 32)
		del.pressed.connect(func() -> void:
			Game.remove_friend(str(nick))
			_toggle_friends()
			_toggle_friends())
		UITheme.dark_button(del)


# ---------- настройки (PIN покупок) ----------
var settings_layer: CanvasLayer


func _toggle_settings() -> void:
	if settings_layer:
		settings_layer.queue_free()
		settings_layer = null
		return
	settings_layer = CanvasLayer.new()
	settings_layer.layer = 50
	add_child(settings_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			_toggle_settings())
	settings_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_layer.add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 0)
	card.add_theme_stylebox_override("panel", UITheme.panel())
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	var title := Label.new()
	title.text = "⚙ НАСТРОЙКИ"
	UITheme.title(title)
	box.add_child(title)

	var note := Label.new()
	note.text = "PIN покупок защищает траты: во время оплаты все скрипты игры заморожены,\nкурсор нельзя спрятать или сдвинуть, а ввод подтверждается PIN."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.modulate = Color(1, 1, 1, 0.55)
	box.add_child(note)

	var has_pin: bool = Game.pin_hash != ""
	var cur_row := HBoxContainer.new()
	cur_row.add_theme_constant_override("separation", 8)
	box.add_child(cur_row)
	var cur_l := Label.new()
	cur_l.text = "Текущий PIN:"
	cur_row.add_child(cur_l)
	var cur_inp := LineEdit.new()
	cur_inp.secret = true
	cur_inp.placeholder_text = "••••"
	cur_inp.custom_minimum_size = Vector2(160, 0)
	cur_row.add_child(cur_inp)

	var new_row := HBoxContainer.new()
	new_row.add_theme_constant_override("separation", 8)
	box.add_child(new_row)
	var new_l := Label.new()
	new_l.text = "Новый PIN:"
	new_row.add_child(new_l)
	var new_inp := LineEdit.new()
	new_inp.secret = true
	new_inp.placeholder_text = "4-8 цифр"
	new_inp.custom_minimum_size = Vector2(160, 0)
	new_row.add_child(new_inp)

	var status := Label.new()
	status.modulate = Color(1, 0.5, 0.5)
	box.add_child(status)

	if not has_pin:
		cur_l.text = "PIN не установлен"
		cur_inp.visible = false

	var set_btn := Button.new()
	set_btn.text = "Установить PIN" if not has_pin else "Изменить PIN"
	set_btn.custom_minimum_size = Vector2(200, 44)
	set_btn.pressed.connect(func() -> void:
		var np := new_inp.text
		if not (np.length() >= 4 and np.length() <= 8 and np.is_valid_int()):
			status.text = "PIN: 4-8 цифр"
			return
		if has_pin and Anticheat.hash_pin(cur_inp.text) != Game.pin_hash:
			status.text = "Неверный текущий PIN"
			return
		Game.pin_hash = Anticheat.hash_pin(np)
		Game.save()
		_toggle_settings()
		_toggle_settings())
	UITheme.gold_button(set_btn)
	box.add_child(set_btn)

	if has_pin:
		var rm := Button.new()
		rm.text = "Убрать PIN"
		rm.custom_minimum_size = Vector2(200, 40)
		rm.pressed.connect(func() -> void:
			if Anticheat.hash_pin(cur_inp.text) != Game.pin_hash:
				status.text = "Неверный текущий PIN"
				return
			Game.pin_hash = ""
			Game.save()
			_toggle_settings()
			_toggle_settings())
		UITheme.dark_button(rm)
		box.add_child(rm)

	var close := Button.new()
	close.text = "Закрыть"
	close.custom_minimum_size = Vector2(120, 40)
	close.pressed.connect(_toggle_settings)
	UITheme.dark_button(close)
	box.add_child(close)


# ---------- магазин скинов ----------
func _skin_card(item: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(230, 240)
	card.add_theme_stylebox_override("panel", UITheme.card())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)

	var swatch := PanelContainer.new()
	swatch.custom_minimum_size = Vector2(0, 70)
	swatch.add_theme_stylebox_override("panel", UITheme.card())
	var sw := ColorRect.new()
	sw.color = item["color"]
	swatch.add_child(sw)
	v.add_child(swatch)

	var name_l := Label.new()
	name_l.text = str(item["name"])
	name_l.add_theme_font_size_override("font_size", 18)
	name_l.add_theme_color_override("font_color", UITheme.CREAM)
	v.add_child(name_l)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 42)
	UITheme.gold_button(btn)
	var id: String = item["id"]
	var price: int = item["price"]
	if Game.equipped == id:
		btn.text = "Надето ✓"
		btn.disabled = true
	elif Game.owned.has(id):
		btn.text = "Надеть"
		btn.pressed.connect(_on_equip.bind(id))
		UITheme.dark_button(btn)
	else:
		btn.text = "🪙 %d" % price
		btn.disabled = Game.focls < price
		btn.pressed.connect(_on_buy.bind(id))
	v.add_child(btn)
	return card


func _on_buy(id: String) -> void:
	if Game.buy(id):
		Game.equip(id)
		_show_shop()


func _on_equip(id: String) -> void:
	Game.equip(id)
	_show_shop()


func _on_logout() -> void:
	Game.save()
	Supabase.sign_out()
	Game.go_to_login()
