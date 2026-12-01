extends PlaceBase
## Sky Parkour 2.0: процедурные уровни (1000), навыки паркура платформы
## (двойной прыжок, wall-run/jump, подкат, присед, урон от падения),
## звёзды, задания, таймер и рекорды, чекпоинты с телепортом сверху,
## инвентарь с аптечками, батуты, бустеры, лёд, пилы, боты с никами.

const CharModel := preload("res://scripts/char_model.gd")
const LEVELS := 1000
const CARPET_ID := "carpet"
const BOT_NICKS := [["ProRunner", 4.0, false], ["Гость_1337", 3.5, false], ["xX_SpeedXx", 4.5, true]]
const BOT_PHRASES := ["кто быстрее до финиша?", "на 50-м уровне становится жёстко", "я нашёл секретную монету!", "wall-run спасает всегда", "го реванш!", "осторожно, пилы на 30-м"]

var world: Node3D
var level := 1
var cz := 0.0
var cy := 0.0
var cp_list: Array = []
var spinners: Array = []
var orbs: Array = []
var stars_run := 0
var run_time := 0.0
var run_done := false
var bots: Array = []
var chat_t := 7.0

# HUD уровня
var hud2: CanvasLayer
var hp_fill: ColorRect
var lvl_label: Label
var cp_label: Label
var time_label: Label
var stars_label: Label
var quest_label: Label

var fuel_fill: ColorRect
var fuel_bg: ColorRect


func _ready() -> void:
	super()
	Game.define_item({"id": "medkit", "name": "Аптечка", "desc": "Используй (V): +40 HP.", "color": Color(0.9, 0.25, 0.25)})
	_build_hud2()
	Anticheat.watch(player, Game.username)
	Anticheat.suspected.connect(_on_suspect)
	Anticheat.banned.connect(_on_anticheat_ban)
	player.item_used.connect(_on_item_used)
	_load_level(1)


func _hint_text() -> String:
	var t := super()
	t += "   Ctrl - подкат/присед   Space x2 - двойной прыжок   у стен - wall-run"
	return t


func _on_player_spawned() -> void:
	player.flying_changed.connect(_on_flying_changed)
	_apply_char_mods()
	player.max_jumps = 2
	player.inventory_enabled = true
	player.item_used.connect(_on_item_used)
	Anticheat.watch(player, Game.username)
	Anticheat.banned.connect(_on_anticheat_ban)


func _apply_char_mods() -> void:
	player.speed_mult = 1.3 if Game.has_item("amulet_speed") else 1.0
	player.jump_mult = 1.3 if Game.has_item("amulet_jump") else 1.0
	player.jetpack_enabled = Game.has_item("jetpack")


func _on_item_used(id: String) -> void:
	if id == "medkit":
		player.heal(40.0)
		show_toast("+40 HP")


func on_suspect(_nick: String, msg: String) -> void:
	show_toast(msg)


func _on_suspect(nick: String, msg: String) -> void:
	show_toast(msg)


func _on_anticheat_ban(nick: String, reason: String) -> void:
	for b in bots.duplicate():
		if is_instance_valid(b) and b.nick == nick:
			_burst(b.global_position + Vector3(0, 1.2, 0), Color(0.8, 0.1, 0.1), 18, 6.0)
			b.ban_vanish()
			bots.erase(b)
	show_toast("🚨 Античит: %s забанен (%s)" % [nick, reason])


func _on_flying_changed(_on: bool) -> void:
	pass


# ---------- мир уровня ----------
func _clear_world() -> void:
	if world and is_instance_valid(world):
		world.queue_free()
	world = Node3D.new()
	add_child(world)
	cz = 0.0
	cy = 0.0
	course_points.clear()
	cp_list.clear()
	spinners.clear()
	orbs.clear()


func w_box(pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = pos
	_attach_box(b, size, color)
	world.add_child(b)
	return b


func w_sign(text: String, pos: Vector3) -> void:
	add_sign(text, pos)


func w_cp(pos: Vector3) -> void:
	# чекпоинт: флаг + зона активации
	w_box(pos + Vector3(1.6, 0.9, 0), Vector3(0.14, 1.8, 0.14), Color(0.9, 0.85, 0.7))
	var flag := add_visual_box(world, Vector3(0.7, 0.4, 0.05), pos + Vector3(1.85, 1.6, 0), Color(0.3, 0.8, 0.45))
	flag.name = "cp_flag"
	var area := Area3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(6, 3, 6)
	cs.shape = sh
	cs.position = pos + Vector3(0, 1.5, 0)
	area.add_child(cs)
	world.add_child(area)
	area.body_entered.connect(func(body: Node3D) -> void:
		if body is Player and cp_idx < cp_list.size() - 1 and _cp_of(pos) >= 0:
			pass)
	# активация: ближайший чекпоинт становится точкой возрождения
	area.body_entered.connect(_on_cp_zone.bind(cp_list.size() - 1))


func _on_cp_zone(i: int, body: Node3D) -> void:
	if body is Player and i > cp_idx:
		cp_idx = i
		player.spawn_position = cp_list[i] + Vector3(0, 1.2, 0)
		show_toast("Чекпоинт %d/%d сохранён" % [i + 1, cp_list.size()])
		_hud_cp()


func _cp_of(_pos: Vector3) -> int:
	return -1


# ---------- генерация уровня ----------
func _load_level(n: int) -> void:
	level = clampi(n, 1, LEVELS)
	_clear_world()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000000 + n * 7919
	var theme := (n - 1) % 5
	var pal: Array = [
		[Color(0.3, 0.7, 0.35), Color(0.32, 0.72, 0.4)],
		[Color(0.3, 0.55, 0.75), Color(0.35, 0.6, 0.8)],
		[Color(0.7, 0.55, 0.3), Color(0.75, 0.6, 0.35)],
		[Color(0.6, 0.35, 0.7), Color(0.65, 0.4, 0.75)],
		[Color(0.75, 0.35, 0.3), Color(0.8, 0.4, 0.35)],
	]
	var base: Color = pal[theme][0]
	var base2: Color = pal[theme][1]

	# стартовая площадка
	w_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12), base2)
	w_sign("СТАРТ — УРОВЕНЬ %d" % n, Vector3(0, 4, 3))
	spawn_point = Vector3(0, 1.5, 0)
	cp_list.append(Vector3(0, 1.5, 0))

	var diff := clampf(1.0 + float(n) / 220.0, 1.0, 5.0)
	var sections := 4 + mini(int(float(n) / 55.0), 9)
	for s in sections:
		var pool := ["stones", "zigzag", "pillars"]
		if s >= 1:
			pool.append("beams")
		if s >= 2 and diff > 1.5:
			pool.append("moving")
		if diff > 2.0:
			pool.append("spin")
		if diff > 2.5:
			pool.append("ice")
		if diff > 1.8:
			pool.append("spikes")
		if diff > 2.2:
			pool.append("wallrun")
		if diff > 3.0:
			pool.append("boost")
		var t: String = pool[rng.randi() % pool.size()]
		_build_section(t, rng, diff, base, base2)
		# звёзды над секцией
		for i in rng.randi_range(2, 3):
			var a := rng.randf_range(-3.0, 3.0)
			w_star(Vector3(rng.randf_range(-2.5, 2.5), cy + rng.randf_range(1.0, 2.2), cz + a))
		# чекпоинт каждая 2-я секция
		if s % 2 == 1 and s < sections - 1:
			w_cp(Vector3(0, cy - 0.1, cz))
			cp_list.append(Vector3(0, cy + 1.5, cz))

	# финиш
	w_box(Vector3(0, cy - 0.5, cz - 6), Vector3(10, 1, 10), Color(1.0, 0.8, 0.2))
	w_sign("ФИНИШ %d" % n, Vector3(0, cy + 3.5, cz - 6))
	var fin := Area3D.new()
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = Vector3(8, 3, 3)
	fcs.shape = fsh
	fcs.position = Vector3(0, cy + 1.5, cz - 6)
	fin.add_child(fcs)
	world.add_child(fin)
	fin.body_entered.connect(_on_finish_zone)

	# медкиты на чекпоинтах
	for i in mini(3, cp_list.size()):
		add_pickup(cp_list[i] + Vector3(2.0, 0.4, 0), "medkit")

	_load_level_meta(n)
	_spawn_bots()


func _load_level_meta(n: int) -> void:
	player.spawn_position = Vector3(0, 1.5, 0)
	player.position = player.spawn_position
	player.spawn_position = spawn_point
	cp_idx = 0
	stars_run = 0
	run_time = 0.0
	run_done = false
	level = n


func _on_finish_zone(body: Node3D) -> void:
	if not (body is Player) or run_done:
		return
	run_done = true
	_burst(player.global_position + Vector3(0, 2, 0), Color(1.0, 0.85, 0.3), 40, 9.0)
	# рекорд времени уровня
	var key := "pk_best_L%d" % level
	var best := float(Game.get_place_data(key, 999999.0))
	if run_time < best:
		Game.set_place_data(key, run_time)
		show_toast("🏆 Новый рекорд уровня %d: %.1f с!" % [level, run_time])
	# задание: быстрое прохождение
	if run_time <= 40.0:
		_quest_done("q_fast", "Пройди уровень быстрее 40 секунд")
	# награда звёздами за уровень
	_add_stars(5 + level)


# ---------- сборка секций ----------
func _build_section(t: String, rng: RandomNumberGenerator, diff: float, base: Color, base2: Color) -> void:
	match t:
		"stones":
			for i in 4 + int(rng.randf() * 2.0):
				var gap := 2.5 + rng.randf() * 1.2 + diff * 0.25
				cz -= gap + 3.0
				cy += rng.randf_range(-0.4, 0.7) * diff * 0.4
				w_box(Vector3(rng.randf_range(-2.0, 2.0), cy - 0.5, cz), Vector3(3, 1, 3), base)
				course_points.append(Vector3(0, cy + 0.2, cz))
		"zigzag":
			for i in 5:
				cz -= 4.5
				cy += 0.3 if i % 2 == 0 else -0.2
				w_box(Vector3(2.5 if i % 2 == 0 else -2.5, cy - 0.5, cz), Vector3(2.6, 1, 2.6), base2)
				course_points.append(Vector3(2.5 if i % 2 == 0 else -2.5, cy + 0.2, cz))
		"pillars":
			for i in 4:
				cz -= 5.0
				cy += rng.randf_range(0.0, 1.2)
				w_box(Vector3(rng.randf_range(-2.0, 2.0), cy - 1.4, cz), Vector3(2.4, 2.8, 2.4), base)
				course_points.append(Vector3(0, cy + 0.2, cz))
		"beams":
			for i in 2 + int(rng.randf() * 2.0):
				cz -= 7.0
				w_box(Vector3(0, cy - 0.5, cz), Vector3(1.2, 1, 7.0), base2)
				course_points.append(Vector3(0, cy + 0.2, cz))
		"moving":
			cz -= 7.0
			w_box(Vector3(0, cy - 0.5, cz), Vector3(4, 1, 4), base)
			var mb := AnimatableBody3D.new()
			mb.position = Vector3(0, cy - 0.3, cz - 7)
			_attach_box(mb, Vector3(3.4, 0.5, 3.4), Color(1.0, 0.6, 0.25))
			world.add_child(mb)
			var tw := mb.create_tween().set_loops()
			tw.tween_property(mb, "position:z", cz - 13.0, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(mb, "position:z", cz - 7.0, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			cz -= 14.0
			w_box(Vector3(0, cy - 0.5, cz), Vector3(4, 1, 4), base)
			course_points.append(Vector3(0, cy + 0.2, cz))
		"spin":
			cz -= 4.0
			w_box(Vector3(0, cy - 0.5, cz), Vector3(12, 1, 16), base)
			# вращающаяся балка-ловушка
			var pivot := Node3D.new()
			pivot.position = Vector3(0, cy + 0.4, cz)
			world.add_child(pivot)
			spinners.append(pivot)
			for side in [-1.0, 1.0]:
				var beam := StaticBody3D.new()
				_attach_box(beam, Vector3(7.0, 0.5, 0.5), Color(0.8, 0.2, 0.15))
				beam.position = Vector3(side * 3.5, 0, 0)
				pivot.add_child(beam)
				var ka := Area3D.new()
				var kcs := CollisionShape3D.new()
				var ksh := BoxShape3D.new()
				ksh.size = Vector3(6.8, 0.7, 0.7)
				kcs.shape = ksh
				ka.add_child(kcs)
				beam.add_child(ka)
				ka.body_entered.connect(func(body: Node3D) -> void:
					if body is Player:
						body.hurt(25.0))
			cz -= 8.0
		"ice":
			for i in 3:
				cz -= 6.0
				var b := w_box(Vector3(0, cy - 0.5, cz), Vector3(5, 1, 6), Color(0.55, 0.8, 0.95))
				var za := Area3D.new()
				var zcs := CollisionShape3D.new()
				var zsh := BoxShape3D.new()
				zsh.size = Vector3(5, 2, 6)
				zcs.shape = zsh
				zcs.position = Vector3(0, cy + 0.8, cz)
				za.add_child(zcs)
				world.add_child(za)
				za.body_entered.connect(func(body: Node3D) -> void:
					if body is Player:
						body.slippery = true)
				za.body_exited.connect(func(body: Node3D) -> void:
					if body is Player:
						body.slippery = false)
				course_points.append(Vector3(0, cy + 0.2, cz))
		"spikes":
			cz -= 5.0
			w_box(Vector3(0, cy - 0.5, cz), Vector3(8, 1, 20), base)
			for i in 3 + int(diff):
				add_kill_brick_world(Vector3(rng.randf_range(-3.0, 3.0), cy + 0.35, cz - 8.0 + i * 5.0), Vector3(3.2, 0.3, 1.4))
			cz -= 18.0
		"wallrun":
			# пропасть со стенами: бег по стене между ними
			cz -= 2.0
			w_box(Vector3(-6.5, cy + 3.0, cz - 8.0), Vector3(1, 5, 18), base2)
			w_box(Vector3(6.5, cy + 3.0, cz - 8.0), Vector3(1, 5, 18), base2)
			w_box(Vector3(0, cy - 3.0, cz - 8.0), Vector3(4, 0.4, 16), Color(0.2, 0.1, 0.1))  # лава внизу
			var la := Area3D.new()
			var lcs := CollisionShape3D.new()
			var lsh := BoxShape3D.new()
			lsh.size = Vector3(4, 1, 16)
			lcs.shape = lsh
			lcs.position = Vector3(0, cy - 2.6, cz - 8.0)
			la.add_child(lcs)
			world.add_child(la)
			la.body_entered.connect(func(body: Node3D) -> void:
				if body is Player:
					body.hurt(60.0))
			cz -= 18.0
		"boost":
			# батут + бустер + длинный пролёт
			var jp := w_box(Vector3(0, cy - 0.2, cz - 2.0), Vector3(3, 0.5, 3), Color(1.0, 0.5, 0.15))
			var ja := Area3D.new()
			var jcs := CollisionShape3D.new()
			var jsh := BoxShape3D.new()
			jsh.size = Vector3(3, 1.4, 3)
			jcs.shape = jsh
			jcs.position = Vector3(0, cy + 0.6, cz - 2.0)
			ja.add_child(jcs)
			world.add_child(ja)
			ja.body_entered.connect(func(body: Node3D) -> void:
				if body is Player:
					body.velocity.y = 21.0)
			cz -= 8.0
			cy += 1.0
			w_box(Vector3(0, cy - 0.5, cz), Vector3(4, 1, 4), base2)
			var bp := Area3D.new()
			var bcs := CollisionShape3D.new()
			var bsh := BoxShape3D.new()
			bsh.size = Vector3(4, 1.2, 2)
			bcs.shape = bsh
			bcs.position = Vector3(0, cy + 0.9, cz - 2.0)
			bp.add_child(bcs)
			world.add_child(bp)
			bp.body_entered.connect(func(body: Node3D) -> void:
				if body is Player:
					body.velocity += Vector3(0, 6.0, -22.0))
			cz -= 16.0
			cy += 1.5
			w_box(Vector3(0, cy - 0.5, cz), Vector3(6, 1, 6), base)
			course_points.append(Vector3(0, cy + 0.2, cz))


func add_kill_brick_world(pos: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.position = pos
	_attach_box(b, size, Color(0.9, 0.15, 0.1))
	world.add_child(b)
	var a := Area3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size + Vector3(0.3, 0.3, 0.3)
	cs.shape = sh
	a.position = pos
	a.add_child(cs)
	world.add_child(a)
	a.body_entered.connect(func(body: Node3D) -> void:
		if body is Player:
			body.hurt(25.0))


func w_star(pos: Vector3) -> void:
	var orb := Area3D.new()
	orb.position = pos
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.1
	cs.shape = sh
	orb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.36, 0.36, 0.36)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.3)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.3)
	mat.emission_energy_multiplier = 1.4
	bm.material = mat
	mi.mesh = bm
	orb.add_child(mi)
	world.add_child(orb)
	orbs.append(orb)
	orb.set_meta("mesh", mi)
	orb.body_entered.connect(func(body: Node3D) -> void:
		if body is Player and orbs.has(orb):
			orbs.erase(orb)
			stars_run += 1
			Game.set_place_data("pk_stars_total", int(Game.get_place_data("pk_stars_total", 0)) + 1)
			_burst(pos, Color(1.0, 0.85, 0.3), 10, 4.0)
			_quest_check()
			_hud_stars()
			orb.queue_free())


# ---------- загрузка уровня / переключатель ----------
func _load_level(n: int) -> void:
	level = clampi(n, 1, LEVELS)
	_clear_world()
	gen_world(n)
	_load_level_meta(n)
	# заявки/задания: прогресс уровня
	Game.set_place_data("pk_level", level)
	if int(Game.get_place_data("pk_level_reached", 1)) < level:
		Game.set_place_data("pk_level_reached", level)
		if level >= 10:
			_quest_done("q_lvl10", "Достигни уровня 10")
	_hud_all()


func gen_world(n: int) -> void:
	# Вся генерация уровня в одном месте (см. _build_world-ветку ниже)
	_build_level(n)


func _build_level(n: int) -> void:
	_build_world_level(n)


func _build_world_level(n: int) -> void:
	_gen_level_content(n)


func _gen_level_content(n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000000 + n * 7919
	var theme := (n - 1) % 5
	var pal: Array = [
		[Color(0.3, 0.7, 0.35), Color(0.34, 0.74, 0.42)],
		[Color(0.3, 0.55, 0.75), Color(0.36, 0.62, 0.82)],
		[Color(0.7, 0.55, 0.3), Color(0.76, 0.62, 0.36)],
		[Color(0.6, 0.35, 0.7), Color(0.66, 0.42, 0.76)],
		[Color(0.75, 0.35, 0.3), Color(0.8, 0.42, 0.36)],
	]
	var base: Color = pal[theme][0]
	var base2: Color = pal[theme][1]

	w_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12), base2)
	w_sign("СТАРТ — УРОВЕНЬ %d" % n, Vector3(0, 4, 3))
	spawn_point = Vector3(0, 1.5, 0)
	cp_list.append(Vector3(0, 1.5, 0))

	var diff := clampf(1.0 + float(n) / 220.0, 1.0, 5.0)
	var sections := 4 + mini(int(float(n) / 55.0), 9)
	for s in sections:
		var pool := ["stones", "zigzag", "pillars"]
		if s >= 1:
			pool.append("beams")
		if s >= 2 and diff > 1.5:
			pool.append("moving")
		if diff > 2.0:
			pool.append("spin")
		if diff > 2.5:
			pool.append("ice")
		if diff > 1.8:
			pool.append("spikes")
		if diff > 2.2:
			pool.append("wallrun")
		if diff > 3.0:
			pool.append("boost")
		var t: String = pool[rng.randi() % pool.size()]
		_build_section(t, rng, diff, base, base2)
		for i in rng.randi_range(2, 3):
			w_star(Vector3(rng.randf_range(-2.5, 2.5), cy + rng.randf_range(1.0, 2.2), cz + rng.randf_range(-3.0, 3.0)))
		if s % 2 == 1 and s < sections - 1:
			w_cp(Vector3(0, cy - 0.1, cz))
			cp_list.append(Vector3(0, cy + 1.5, cz))

	w_box(Vector3(0, cy - 0.5, cz - 6), Vector3(10, 1, 10), Color(1.0, 0.8, 0.2))
	w_sign("ФИНИШ %d" % n, Vector3(0, cy + 3.5, cz - 6))
	var fin := Area3D.new()
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = Vector3(8, 3, 3)
	fcs.shape = fsh
	fcs.position = Vector3(0, cy + 1.5, cz - 6)
	fin.add_child(fcs)
	world.add_child(fin)
	fin.body_entered.connect(_on_finish_zone)

	for i in mini(3, cp_list.size()):
		add_pickup(cp_list[i] + Vector3(2.0, 0.4, 0), "medkit")

	_load_level_meta(n)
	_spawn_bots()
	_hud_all()


func _load_level_meta(_n: int) -> void:
	player.spawn_position = spawn_point
	player.position = spawn_point + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	cp_idx = 0
	stars_run = 0
	run_time = 0.0
	run_done = false


func _spawn_bots() -> void:
	for b in bots.duplicate():
		if is_instance_valid(b):
			b.queue_free()
	bots.clear()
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


# ---------- переключатель уровней и чекпоинтов ----------
func _level_next() -> void:
	_load_level(mini(level + 1, LEVELS))


func _level_prev() -> void:
	_load_level(maxi(level - 1, 1))


func _cp_next() -> void:
	if cp_idx < cp_list.size() - 1:
		cp_idx += 1
		player.position = cp_list[cp_idx] + Vector3(0, 0.6, 0)
		player.velocity = Vector3.ZERO
		player.fall_peak = player.global_position.y
	_hud_cp()


func _cp_prev() -> void:
	if cp_idx > 0:
		cp_idx -= 1
		player.position = cp_list[cp_idx] + Vector3(0, 0.6, 0)
		player.velocity = Vector3.ZERO
		player.fall_peak = player.global_position.y
	_hud_cp()


# ---------- HUD уровня ----------
func _build_hud2() -> void:
	hud2 = CanvasLayer.new()
	hud2.layer = 12
	add_child(hud2)

	# переключатель уровней (сверху слева)
	var lvl_row := HBoxContainer.new()
	lvl_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	lvl_row.offset_left = 16
	lvl_row.offset_right = -260
	lvl_row.offset_top = 8
	lvl_row.add_theme_constant_override("separation", 8)
	hud2.add_child(lvl_row)
	var bl := Button.new()
	bl.text = "◀"
	bl.custom_minimum_size = Vector2(40, 38)
	bl.pressed.connect(_level_prev)
	UITheme.dark_button(bl)
	lvl_row.add_child(bl)
	lvl_label = Label.new()
	lvl_label.text = "УРОВЕНЬ 1/1000"
	lvl_label.add_theme_font_size_override("font_size", 19)
	lvl_label.add_theme_color_override("font_color", UITheme.GOLD_BRIGHT)
	lvl_label.add_theme_color_override("font_outline_color", Color.BLACK)
	lvl_label.add_theme_constant_override("outline_size", 5)
	lvl_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvl_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lvl_row.add_child(lvl_label)
	var br := Button.new()
	br.text = "▶"
	br.custom_minimum_size = Vector2(40, 38)
	br.pressed.connect(func() -> void: _load_level(mini(level + 1, LEVELS)))
	UITheme.dark_button(br)
	lvl_row.add_child(br)

	# переключатель чекпоинтов
	var cp_row := HBoxContainer.new()
	cp_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	cp_row.offset_left = 16
	cp_row.offset_right = -260
	cp_row.offset_top = 52
	cp_row.add_theme_constant_override("separation", 8)
	hud2.add_child(cp_row)
	var cbl := Button.new()
	cbl.text = "◀ ЧП"
	cbl.custom_minimum_size = Vector2(64, 32)
	cbl.pressed.connect(_cp_prev)
	UITheme.dark_button(cbl)
	cp_row.add_child(cbl)
	cp_label = Label.new()
	cp_label.text = "Чекпоинт 1/1"
	cp_label.add_theme_font_size_override("font_size", 15)
	cp_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	cp_label.add_theme_color_override("font_outline_color", Color.BLACK)
	cp_label.add_theme_constant_override("outline_size", 4)
	cp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cp_row.add_child(cp_label)
	var cbr := Button.new()
	cbr.text = "ЧП ▶"
	cbr.custom_minimum_size = Vector2(64, 32)
	cbr.pressed.connect(_cp_next)
	UITheme.dark_button(cbr)
	cp_row.add_child(cbr)
	var tp := Button.new()
	tp.text = "⤒ Телепорт"
	tp.custom_minimum_size = Vector2(110, 32)
	tp.pressed.connect(func() -> void:
		player.position = cp_list[cp_idx] + Vector3(0, 0.6, 0)
		player.velocity = Vector3.ZERO
		player.fall_peak = player.global_position.y)
	UITheme.dark_button(tp)
	cp_row.add_child(tp)

	# время / звёзды / задания
	time_label = Label.new()
	time_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	time_label.offset_left = 16
	time_label.offset_right = -16
	time_label.offset_top = 92
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_label.add_theme_font_size_override("font_size", 22)
	time_label.add_theme_color_override("font_outline_color", Color.BLACK)
	time_label.add_theme_constant_override("outline_size", 6)
	hud2.add_child(time_label)

	stars_label = Label.new()
	stars_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	stars_label.offset_left = 16
	stars_label.offset_top = 120
	stars_label.add_theme_font_size_override("font_size", 18)
	stars_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	stars_label.add_theme_color_override("font_outline_color", Color.BLACK)
	stars_label.add_theme_constant_override("outline_size", 5)
	hud2.add_child(stars_label)

	quest_label = Label.new()
	quest_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	quest_label.offset_left = 16
	quest_label.offset_top = 148
	quest_label.add_theme_font_size_override("font_size", 15)
	quest_label.add_theme_color_override("font_color", Color(0.75, 0.9, 0.75))
	quest_label.add_theme_color_override("font_outline_color", Color.BLACK)
	quest_label.add_theme_constant_override("outline_size", 4)
	hud2.add_child(quest_label)

	# HP-бар
	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0, 0, 0, 0.5)
	hp_bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hp_bg.offset_left = 16
	hp_bg.offset_top = -80
	hp_bg.offset_right = 242
	hp_bg.offset_bottom = -62
	hud2.add_child(hp_bg)
	hp_fill = ColorRect.new()
	hp_fill.color = Color(0.3, 0.85, 0.3)
	hp_fill.position = Vector2(2, 2)
	hp_fill.size = Vector2(222, 14)
	hp_bg.add_child(hp_fill)


func _process(delta: float) -> void:
	# вращение пил
	for s in spinners:
		if is_instance_valid(s):
			s.rotation.y += delta * 1.8
	# звёзды крутятся
	for o in orbs:
		if is_instance_valid(o):
			o.get_node("MeshInstance3D").rotate_y(delta * 2.0)
	if player == null:
		return
	run_time += delta if not run_done else 0.0
	if player:
		hp_fill.size.x = 222.0 * clampf(player.hp / player.max_hp, 0.0, 1.0)
		hp_fill.color = Color(0.85, 0.2, 0.2).lerp(Color(0.3, 0.85, 0.3), clampf(player.hp / player.max_hp, 0.0, 1.0))
	_hud_all()


func _hud_all() -> void:
	_hud_cp()
	_hud_stars()
	lvl_label.text = "УРОВЕНЬ %d/%d" % [level, LEVELS]
	time_label.text = "Время: %.1f с   Рекорд: %.1f с" % [run_time, float(Game.get_place_data("pk_best_L%d" % level, 999999.0))]
	var q1 := int(Game.get_place_data("pk_stars_total", 0))
	var q2 := int(Game.get_place_data("pk_level_reached", 1))
	var q3 := int(Game.get_place_data("q_fast_done", 0))
	quest_label.text = "Задания: звёзды %d/25 • уровень %d/10 • скорость ✓%d" % [q1, q2, q3]


func _hud_cp() -> void:
	cp_label.text = "Чекпоинт %d/%d" % [cp_idx + 1, cp_list.size()]


func _hud_stars() -> void:
	stars_label.text = "⭐ %d за забег" % stars_run


# ---------- задания ----------
func _quest_done(id: String, text: String) -> void:
	var done: Dictionary = Game.get_place_data("quests_done", {})
	if done.has(id):
		return
	done[id] = true
	Game.set_place_data("quests_done", done)
	show_toast("🏅 Задание выполнено: %s" % text)
	Game.add_chat("⚙ Система", "Задание выполнено: %s" % text, "system")


func _quest_check() -> void:
	var total := int(Game.get_place_data("pk_stars_total", 0))
	if total >= 25:
		_quest_done("q_stars25", "Собери 25 звёзд")


# ---------- магазин (B): ковёр, амулеты, джетпак ----------
func shop_items() -> Array:
	return [
		{"id": CARPET_ID, "name": "Ковёр-самолёт", "price": 150, "desc": "F - сесть/слезть, WASD - полёт, Пробел - вверх, Ctrl - вниз.", "color": Color(0.85, 0.25, 0.45)},
		{"id": "amulet_speed", "name": "Амулет скорости", "price": 200, "desc": "Ходьба быстрее на 30% (навсегда).", "color": Color(0.4, 0.8, 1.0)},
		{"id": "amulet_jump", "name": "Амулет прыгучести", "price": 150, "desc": "Прыжок выше на 30% (навсегда).", "color": Color(0.4, 1.0, 0.6)},
		{"id": "jetpack", "name": "Джетпак", "price": 500, "desc": "Пробел в воздухе - тяга. Топливо копится на земле.", "color": Color(0.9, 0.5, 0.2)},
	]


func _apply_char_mods() -> void:
	player.speed_mult = 1.3 if Game.has_item("amulet_speed") else 1.0
	player.jump_mult = 1.3 if Game.has_item("amulet_jump") else 1.0
	player.jetpack_enabled = Game.has_item("jetpack")


func _on_item_used(id: String) -> void:
	if id == "medkit":
		player.heal(40.0)
		show_toast("+40 HP")


# ---------- боты с никами и лицами ----------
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
