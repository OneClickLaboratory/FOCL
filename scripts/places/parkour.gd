extends PlaceBase
## Пример «игры креатора» на API товаров: паркур, а в магазине (B) продаётся
## ковёр-самолёт. Товар объявлен в shop_items(), поведение - в этом же скрипте.

const FINISH_REWARD := 50
const CARPET_ID := "carpet"
const BOT_NICKS := [["ProRunner", 4.0, false], ["Гость_1337", 3.5, false], ["xX_SpeedXx", 4.5, true]]

const CharModel := preload("res://scripts/char_model.gd")

var cz := -6.0   # текущая позиция по Z (край последней платформы)
var cy := 0.0    # текущая высота верхней грани
var idx := 0
var finished := false
var carpet: Node3D
var bots: Array = []
var course_points: Array = []
var fuel_fill: ColorRect
var fuel_bg: ColorRect
var chat_t := 7.0

const BOT_PHRASES := ["кто быстрее до финиша?", "этот паркур не сложный", "красивый закат тут", "я нашёл секретную монету!", "го реванш!", "осторожно, красные блоки"]


func _ready() -> void:
	super()
	_build_fuel_ui()
	Anticheat.suspected.connect(_on_suspect)


func _on_suspect(_nick: String, msg: String) -> void:
	show_toast(msg)


func _build_fuel_ui() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 11
	add_child(ui)
	fuel_bg = ColorRect.new()
	fuel_bg.color = Color(0, 0, 0, 0.5)
	fuel_bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	fuel_bg.offset_left = 16
	fuel_bg.offset_top = -58
	fuel_bg.offset_right = 196
	fuel_bg.offset_bottom = -48
	fuel_bg.visible = false
	ui.add_child(fuel_bg)
	fuel_fill = ColorRect.new()
	fuel_fill.color = Color(1.0, 0.6, 0.2)
	fuel_fill.position = Vector2(2, 2)
	fuel_fill.size = Vector2(176, 6)
	fuel_bg.add_child(fuel_fill)


func _process(delta: float) -> void:
	if player == null or fuel_bg == null:
		return
	fuel_bg.visible = player.jetpack_enabled
	if player.jetpack_enabled:
		fuel_fill.size.x = 176.0 * player.jetpack_fuel / player.JETPACK_FUEL_MAX
	# боты болтают в чате
	chat_t -= delta
	if chat_t <= 0.0:
		chat_t = randf_range(9.0, 16.0)
		if bots.size() > 0:
			var b = bots.pick_random()
			Game.add_chat(str(b.nick), BOT_PHRASES[randi() % BOT_PHRASES.size()], "bot")


# ----- товары плейса (магазин, клавиша B) -----
func shop_items() -> Array:
	return [
		{
			"id": CARPET_ID,
			"name": "Ковёр-самолёт",
			"price": 150,
			"desc": "Летающий ковёр из сказки: F - сесть/слезть, WASD - полёт, Пробел - вверх, Ctrl - вниз.",
			"color": Color(0.85, 0.25, 0.45),
		},
		{
			"id": "amulet_speed",
			"name": "Амулет скорости",
			"price": 200,
			"desc": "Ходьба быстрее на 30% (навсегда).",
			"color": Color(0.4, 0.8, 1.0),
		},
		{
			"id": "amulet_jump",
			"name": "Амулет прыгучести",
			"price": 150,
			"desc": "Прыжок выше на 30% (навсегда).",
			"color": Color(0.4, 1.0, 0.6),
		},
		{
			"id": "jetpack",
			"name": "Джетпак",
			"price": 500,
			"desc": "Пробел в воздухе - тяга. Топливо (3 с) копится, когда стоишь на земле.",
			"color": Color(0.9, 0.5, 0.2),
		},
	]


func _apply_char_mods() -> void:
	player.speed_mult = 1.3 if Game.has_item("amulet_speed") else 1.0
	player.jump_mult = 1.3 if Game.has_item("amulet_jump") else 1.0
	player.jetpack_enabled = Game.has_item("jetpack")


func on_item_purchased(item: Dictionary) -> void:
	match str(item["id"]):
		CARPET_ID:
			show_toast("Жми F, чтобы сесть на ковёр!")
		"jetpack":
			_apply_char_mods()
			show_toast("Джетпак: Пробел в воздухе - тяга!")
		_:
			_apply_char_mods()
			show_toast("Амулет активен - он навсегда!")


# ----- ковёр: включаем общую возможность полёта у игрока -----
func _on_player_spawned() -> void:
	player.flying_changed.connect(_on_flying_changed)
	_apply_char_mods()
	_spawn_bots()
	Anticheat.watch(player, Game.username)
	Anticheat.banned.connect(_on_anticheat_ban)


func _on_anticheat_ban(nick: String, reason: String) -> void:
	for b in bots.duplicate():
		if is_instance_valid(b) and b.nick == nick:
			_burst(b.global_position + Vector3(0, 1.2, 0), Color(0.8, 0.1, 0.1), 18, 6.0)
			b.ban_vanish()
			bots.erase(b)
	show_toast("🚨 Античит: %s забанен (%s)" % [nick, reason])


func _spawn_bots() -> void:
	if course_points.is_empty():
		return
	for i in BOT_NICKS.size():
		var conf: Array = BOT_NICKS[i]
		var b := ParkourBot.new()
		b.nick = str(conf[0])
		b.base_speed = float(conf[1])
		b.speed = float(conf[1])
		b.is_cheater = bool(conf[2])
		b.place = self
		b.points = course_points
		b.idx = (i * 4) % course_points.size()
		b.position = course_points[b.idx]
		add_child(b)
		bots.append(b)
		Anticheat.watch(b, b.nick)


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.physical_keycode != KEY_F:
		return
	if Game.is_ui_blocked() or player == null or player.dead:
		return
	if Game.has_item(CARPET_ID):
		player.set_flying(not player.flying)


func _on_flying_changed(on: bool) -> void:
	if on:
		carpet = Node3D.new()
		player.model.add_child(carpet)
		add_visual_box(carpet, Vector3(1.7, 0.06, 2.6), Vector3(0, 0.09, 0.15), Color(0.78, 0.2, 0.36))
		add_visual_box(carpet, Vector3(1.74, 0.06, 0.18), Vector3(0, 0.1, 0.85), Color(1.0, 0.8, 0.25))
		add_visual_box(carpet, Vector3(1.74, 0.06, 0.18), Vector3(0, 0.1, -0.55), Color(1.0, 0.8, 0.25))
	elif carpet:
		carpet.queue_free()
		carpet = null


func _hint_text() -> String:
	var t := super()
	if Game.has_item(CARPET_ID):
		t += "   F - ковёр"
	return t


func _build_world() -> void:
	spawn_point = Vector3(0, 1.5, 0)

	# Старт
	add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12), Color(0.3, 0.7, 0.35))
	add_sign("START", Vector3(0, 4, 3))

	# 1) Камни разной высоты
	var xs := [0.0, 2.0, -2.0, 1.5, -1.5, 0.0]
	var dys := [0.0, 0.5, 0.5, 0.0, 0.5, 0.0]
	for i in xs.size():
		stone(xs[i], dys[i], 3.0, 3.0)

	# 2) Узкая балка
	stone(0.0, 0.0, 1.2, 3.0, 12.0)

	# 3) Чекпоинт
	stone(0.0, 0.0, 8.0, 3.0, 8.0, Color(0.3, 0.8, 0.9))
	_checkpoint(Vector3(0, cy, cz + 4.0))

	# 4) Зигзаг
	for i in 6:
		stone(2.5 if i % 2 == 0 else -2.5, 0.0, 2.5, 2.5)

	# 5) Движущаяся платформа через пропасть
	stone(0.0, 0.0, 6.0, 3.0, 6.0, Color(0.9, 0.7, 0.3))
	_moving_platform(cz)
	stone(0.0, 0.0, 6.0, 16.0, 6.0, Color(0.3, 0.8, 0.9))
	_checkpoint(Vector3(0, cy, cz + 3.0))

	# 6) Красные блоки на полу - перепрыгивай!
	stone(0.0, 0.0, 8.0, 3.0, 20.0, Color(0.85, 0.85, 0.9))
	var zc := cz + 10.0
	for o in [-7.0, -3.0, 1.0, 5.0, 8.0]:
		add_kill_brick(Vector3(0, cy + 0.2, zc + o), Vector3(8, 0.4, 1))

	# 7) Лестница вверх
	for i in 6:
		stone(0.0, 1.0, 3.0, 2.5, 3.0)

	# 8) Финиш
	stone(0.0, 0.5, 10.0, 3.0, 10.0, Color(1.0, 0.8, 0.2))
	add_sign("FINISH", Vector3(0, cy + 4, cz + 5))
	add_trigger(Vector3(0, cy + 1.5, cz + 5), Vector3(10, 3, 10), _on_finish)

	# 9) Прилавок магазина у старта
	_shop_stand(Vector3(-4.0, 0.0, 3.6))


func _shop_stand(p: Vector3) -> void:
	# Прилавок со свёрнутым ковром-самолётом: покупка - клавишей B.
	add_box(p + Vector3(0, 0.55, 0), Vector3(2.6, 1.1, 1.0), Color(0.55, 0.38, 0.22))
	add_box(p + Vector3(0, 1.16, 0), Vector3(3.0, 0.12, 1.3), Color(0.35, 0.24, 0.14))
	add_box(p + Vector3(0.6, 1.4, 0), Vector3(0.45, 0.45, 1.4), Color(0.78, 0.2, 0.36))
	add_box(p + Vector3(0.6, 1.4, 0.45), Vector3(0.47, 0.47, 0.16), Color(1.0, 0.8, 0.25))
	add_box(p + Vector3(0.6, 1.4, -0.45), Vector3(0.47, 0.47, 0.16), Color(1.0, 0.8, 0.25))
	add_box(p + Vector3(-1.3, 1.9, 0.55), Vector3(0.15, 3.8, 0.15), Color(0.4, 0.27, 0.16))
	add_box(p + Vector3(1.3, 1.9, 0.55), Vector3(0.15, 3.8, 0.15), Color(0.4, 0.27, 0.16))
	add_box(p + Vector3(0, 3.85, 0.2), Vector3(3.4, 0.15, 1.7), Color(0.8, 0.25, 0.25))
	add_sign("МАГАЗИН (B)", p + Vector3(0, 4.6, 0.2))


func stone(x: float, dy: float, size: float, gap: float, length := -1.0, color := Color(0, 0, 0, 0)) -> void:
	if length < 0.0:
		length = size
	if color.a == 0.0:
		color = Color.from_hsv(fmod(idx * 0.07, 1.0), 0.45, 0.95)
	idx += 1
	cz -= gap + length / 2.0
	cy += dy
	add_box(Vector3(x, cy - 0.5, cz), Vector3(size, 1.0, length), color)
	course_points.append(Vector3(x, cy + 0.2, cz))
	cz -= length / 2.0


func _moving_platform(near_z: float) -> void:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = true
	body.position = Vector3(0, cy - 0.5, near_z - 2.5)
	_attach_box(body, Vector3(4, 1, 4), Color(1.0, 0.5, 0.2))
	add_child(body)
	var tw := body.create_tween().set_loops()
	tw.tween_property(body, "position:z", near_z - 13.5, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.5)
	tw.tween_property(body, "position:z", near_z - 2.5, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.5)


func _checkpoint(pos: Vector3) -> void:
	var respawn := pos + Vector3(0, 1.5, 0)
	add_box(Vector3(pos.x + 3.0, pos.y + 1.0, pos.z), Vector3(0.2, 2.0, 0.2), Color(1, 0.9, 0.2))
	add_trigger(pos + Vector3(0, 1.5, 0), Vector3(8, 3, 8), _on_checkpoint.bind(respawn))


func _on_checkpoint(p: Player, respawn: Vector3) -> void:
	if p.spawn_position != respawn:
		p.spawn_position = respawn
		show_toast("Чекпоинт сохранён")


func _on_finish(_p: Player) -> void:
	if finished:
		return
	finished = true
	show_toast("Финиш! Ты справился 🎉")


# ---------- боты-«игроки» с лицами и никами ----------
class ParkourBot extends Node3D:
	var nick := ""
	var base_speed := 4.0
	var speed := 4.0
	var is_cheater := false
	var place
	var points: Array = []
	var idx := 1
	var vis: Node3D
	var hacked := false
	var hack_t := 8.0
	var banned_flag := false
	var velocity := Vector3.ZERO
	var bob_t := 0.0

	func _ready() -> void:
		add_to_group("bots")
		vis = Node3D.new()
		add_child(vis)
		var color := Color.from_hsv(randf(), 0.45, 0.8)
		place.CharModel.build(vis, color)
		var nick_l := Label3D.new()
		nick_l.text = nick + ("  [чит]" if is_cheater else "")
		nick_l.position = Vector3(0, 2.35, 0)
		nick_l.font_size = 32
		nick_l.pixel_size = 0.01
		nick_l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		nick_l.modulate = Color(1.0, 0.4, 0.35) if is_cheater else Color(0.95, 0.9, 0.78)
		nick_l.outline_size = 10
		add_child(nick_l)

	func _physics_process(delta: float) -> void:
		if banned_flag or points.is_empty():
			return
		# читер "запускает чит" через 8 секунд после спавна
		if is_cheater and not hacked:
			hack_t -= delta
			if hack_t <= 0.0:
				hacked = true
				speed = base_speed * 10.0
				place.show_toast("🚨 %s запустил SpeedHack!" % nick)
				Game.add_chat(nick, "смотрите как я УМЕЮ!! тут не поймут))", "bot")
		bob_t += delta * (2.0 + speed * 0.4)
		vis.position.y = absf(sin(bob_t)) * 0.06
		var target: Vector3 = points[idx]
		var to: Vector3 = target - global_position
		to.y = 0.0
		if to.length() < 0.7:
			idx = (idx + 1) % points.size()
		else:
			var dir := to.normalized()
			velocity = Vector3(dir.x, 0, dir.z) * speed
			global_position += velocity * delta
			vis.rotation.y = lerp_angle(vis.rotation.y, atan2(-dir.x, -dir.z), 8.0 * delta)

	func ban_vanish() -> void:
		banned_flag = true
		queue_free()
