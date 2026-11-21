class_name UITheme
extends RefCounted
## Единый стиль интерфейса «Золотой Фокус» (арт-деко):
## тёмное стекло + золото + слоновая кость. Подключай через
## const UITheme := preload("res://scripts/ui_theme.gd") и вызывай статические funcs.

const GOLD := Color(0.9, 0.72, 0.25)
const GOLD_BRIGHT := Color(1.0, 0.84, 0.4)
const GOLD_DIM := Color(0.9, 0.72, 0.25, 0.42)
const CREAM := Color(0.95, 0.91, 0.8)
const INK := Color(0.06, 0.075, 0.11)


## Основная панель: тёмное стекло, золотая рамка, мягкая тень.
static func panel() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.07, 0.105, 0.97)
	sb.set_corner_radius_all(14)
	sb.border_color = GOLD_DIM
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 14
	sb.set_content_margin_all(18)
	return sb


## Карточка внутри панели.
static func card() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.12, 0.17, 0.92)
	sb.set_corner_radius_all(9)
	sb.border_color = Color(1, 1, 1, 0.07)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(10)
	return sb


## Заголовок: золото, крупно.
static func title(label: Label) -> void:
	label.add_theme_color_override("font_color", GOLD_BRIGHT)
	label.add_theme_font_size_override("font_size", 24)


## Золотая кнопка (главное действие).
static func gold_button(b: Button, big := false) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = GOLD
	normal.set_corner_radius_all(8)
	normal.set_content_margin_all(10)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = GOLD_BRIGHT
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(0.72, 0.55, 0.16)
	var disabled: StyleBoxFlat = normal.duplicate()
	disabled.bg_color = Color(0.32, 0.3, 0.24, 0.7)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_disabled_color", Color(0.72, 0.7, 0.62, 0.75))
	b.add_theme_font_size_override("font_size", 20 if big else 17)


## Тёмная кнопка с золотой рамкой (выбор ставки/цвета/переключатель).
static func dark_button(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.13, 0.15, 0.2)
	normal.set_corner_radius_all(8)
	normal.border_color = GOLD_DIM
	normal.set_border_width_all(1)
	normal.set_content_margin_all(9)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.2, 0.23, 0.3)
	hover.border_color = GOLD
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = GOLD
	pressed.border_color = GOLD
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", CREAM)
	b.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_font_size_override("font_size", 16)


## Шапка приложения: тёмное стекло с золотой линией снизу.
static func header() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.065, 0.1, 0.98)
	sb.border_color = GOLD_DIM
	sb.border_width_bottom = 2
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 8
	return sb


## Круглая точка (онлайн-индикатор) для контейнеров.
static func dot(color: Color, d := 10.0) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(d, d)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(d / 2.0))
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Круг в абсолютных координатах (для обложек).
static func circle(parent: Node, color: Color, d: float, pos: Vector2) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(d / 2.0))
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.size = Vector2(d, d)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


static func _art_rect(root: Control, c: Color, pos: Vector2, sz: Vector2) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	return p


static func _art_label(root: Node, text: String, pos: Vector2, fsize: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l


## Процедурная «обложка» плейса - без единого ассета, только формы и цвет.
static func place_art(id: String, parent: Node, size: Vector2) -> Control:
	var root := Control.new()
	root.custom_minimum_size = size
	root.clip_contents = true
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(root)
	var w := size.x
	var h := size.y

	match id:
		"parkour":
			_art_rect(root, Color(0.5, 0.72, 0.92), Vector2.ZERO, Vector2(w, h * 0.68))
			circle(root, Color(0.98, 0.92, 0.7), h * 0.3, Vector2(w * 0.68, h * 0.08))
			_art_rect(root, Color(0.2, 0.5, 0.28), Vector2(0, h * 0.68), Vector2(w, h * 0.32))
			_art_rect(root, Color(0.3, 0.68, 0.38), Vector2(w * 0.08, h * 0.52), Vector2(w * 0.26, h * 0.1))
			_art_rect(root, Color(0.3, 0.68, 0.38), Vector2(w * 0.44, h * 0.4), Vector2(w * 0.22, h * 0.09))
			_art_rect(root, Color(0.3, 0.68, 0.38), Vector2(w * 0.72, h * 0.3), Vector2(w * 0.2, h * 0.08))
			circle(root, Color(1.0, 0.82, 0.25), h * 0.1, Vector2(w * 0.36, h * 0.28))
			circle(root, Color(1.0, 0.82, 0.25), h * 0.1, Vector2(w * 0.62, h * 0.18))
			_art_rect(root, Color(0.25, 0.4, 0.85), Vector2(w * 0.46, h * 0.22), Vector2(w * 0.07, h * 0.18))
			_art_rect(root, Color(0.96, 0.8, 0.45), Vector2(w * 0.475, h * 0.12), Vector2(w * 0.045, h * 0.1))
		"zombies":
			_art_rect(root, Color(0.05, 0.05, 0.09), Vector2.ZERO, Vector2(w, h))
			circle(root, Color(0.72, 0.14, 0.12), h * 0.42, Vector2(w * 0.56, h * 0.08))
			_art_rect(root, Color(0.02, 0.02, 0.04), Vector2(0, h * 0.72), Vector2(w, h * 0.28))
			for i in 4:
				var bx := w * (0.12 + i * 0.22)
				_art_rect(root, Color(0.1, 0.16, 0.1), Vector2(bx, h * 0.52), Vector2(w * 0.06, h * 0.2))
				_art_rect(root, Color(0.1, 0.16, 0.1), Vector2(bx + w * 0.008, h * 0.44), Vector2(w * 0.045, h * 0.08))
			_art_rect(root, Color(0.5, 0.06, 0.06, 0.35), Vector2(0, h * 0.62), Vector2(w, h * 0.1))
		"casino":
			_art_rect(root, Color(0.07, 0.09, 0.15), Vector2.ZERO, Vector2(w, h))
			circle(root, Color(0.85, 0.67, 0.22), h * 0.62, Vector2(w * 0.5 - h * 0.31, h * 0.19))
			circle(root, Color(0.1, 0.12, 0.18), h * 0.44, Vector2(w * 0.5 - h * 0.22, h * 0.28))
			for i in 4:
				var a := TAU * i / 4.0 + 0.4
				circle(root, Color(0.78, 0.12, 0.1) if i % 2 == 0 else Color(0.92, 0.9, 0.85), h * 0.1, Vector2(w * 0.5 + cos(a) * h * 0.24 - h * 0.05, h * 0.5 + sin(a) * h * 0.24 - h * 0.05))
			_art_rect(root, Color(0.85, 0.67, 0.22), Vector2(0, h * 0.06), Vector2(w, h * 0.03))
			_art_rect(root, Color(0.85, 0.67, 0.22), Vector2(0, h * 0.9), Vector2(w, h * 0.03))
			_art_label(root, "★", Vector2(w * 0.12, h * 0.12), int(h * 0.35), Color(1.0, 0.84, 0.4))
		_:
			_art_rect(root, Color(0.3, 0.35, 0.45), Vector2.ZERO, Vector2(w, h))
			_art_label(root, "?", Vector2(w * 0.45, h * 0.2), int(h * 0.5), Color(1, 1, 1, 0.4))
	return root
