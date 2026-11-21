extends Node
## Античит платформы FOCL (учебный):
## 1) Подпись профиля - файл подделали, подпись не сходится -> бан.
## 2) Правдоподобность - невероятные значения (миллионы Focls, рекорды) -> бан.
## 3) Монитор скорости/телепорта - длительное превышение лимита -> бан
##    (рывок игрока в белый список).
## 4) Скачок валюты - разовый +20000 Focls -> бан.
## 5) Бан-система: user://bans.json с подписью, бан-экран, команды консоли.

signal banned(nick: String, reason: String)
signal suspected(nick: String, msg: String)

const SALT := "FOCL::anti-cheat::v1::7f3a"
const POLL_INTERVAL := 2.0
const SPEED_LIMIT := 13.0
const SPEED_GRACE := 0.5
const SPEED_STRIKES_TO_BAN := 3
const FOC_JUMP_LIMIT := 200000
const BANS_PATH := "user://bans.json"
const REPORT_PATH := "user://ac_report.json"
const WATCHDOG_HB_PATH := "user://ac_watchdog.json"
const WATCHDOG_HB_TIMEOUT := 20.0

const Payouts := preload("res://scripts/payouts.gd")

var watchers: Array = []  # [{"node": Node, "nick": String, "accum": float}]
var strikes: Dictionary = {}  # ник -> подозрения (скорость - не бан сразу)
var poll_t := 0.0
var self_cheat_t := 0.0
var ban_screen: CanvasLayer
var last_focls := 0
var watchdog_active := false


func _ready() -> void:
	Game.focls_changed.connect(_on_focls_changed)
	last_focls = Game.focls
	_spawn_watchdog()


# ---------- подпись профиля (скаляры; место-данные проверяются правдоподобностью) ----------
func sign_payload(data: Dictionary) -> String:
	var items := ",".join(data.get("items", []))
	var owned := ",".join(data.get("owned", []))
	var cos_pairs := []
	var cos: Dictionary = data.get("cos", {})
	for k in cos.keys():
		cos_pairs.append("%s:%s" % [k, cos[k]])
	cos_pairs.sort()
	var raw := "%s|%d|%s|%s|%s|%d|%s|%s" % [SALT, int(data.get("focls", 0)), data.get("equipped", ""), items, owned, (data.get("place_data", {}) as Dictionary).size(), "|".join(cos_pairs), str(data.get("pin_hash", ""))]
	return raw.sha256_text().substr(0, 32)


## PIN покупок хранится только хешем (устанавливается в настройках).
func hash_pin(pin: String) -> String:
	return (SALT + "pin|" + pin).sha256_text().substr(0, 32)


func _profile_path() -> String:
	return "user://profile_%s.json" % Game.user_id.validate_filename()


## "" - профиль чист; иначе - причина бана.
func verify_profile_file() -> String:
	var path := _profile_path()
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	var text := f.get_as_text()
	f.close()
	var raw = JSON.parse_string(text)
	if not (raw is Dictionary):
		return ""
	var data: Dictionary = raw.get("data", {})
	if raw.has("sig"):
		if str(raw["sig"]) != sign_payload(data):
			return "Подпись профиля не совпадает (файл изменён сторонней программой)"
	elif raw.has("data"):
		return "Подпись профиля отсутствует"
	var focls := int(data.get("focls", 0))
	if focls < 0 or focls > 5000000:
		return "Невероятное количество Focls: %d" % focls
	for key in [["focls", 5000000], ["best_wave", 10000], ["biggest_win", 1000000], ["spins", 1000000], ["total_kills", 1000000], ["skulls", 10000000], ["skulls_earned", 10000000]]:
		for place_id in (data.get("place_data", {}) as Dictionary):
			var v: int = int((data["place_data"][place_id] as Dictionary).get(key[0], 0))
			if v < 0 or v > int(key[1]):
				return "Невероятная статистика в %s: %s = %d" % [place_id, key[0], v]
	return ""


# ---------- баны ----------
func _bans_read() -> Dictionary:
	if not FileAccess.file_exists(BANS_PATH):
		return {"bans": {}}
	var f := FileAccess.open(BANS_PATH, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if not (data is Dictionary) or str(data.get("sig", "")) != sign_bans(data.get("bans", {})):
		return {"bans": {}}
	return data


func sign_bans(bans: Dictionary) -> String:
	var keys := bans.keys()
	keys.sort()
	var raw := SALT + "|".join(keys)
	return raw.sha256_text().substr(0, 32)


func _bans_write(bans: Dictionary) -> void:
	var f := FileAccess.open(BANS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"bans": bans, "sig": sign_bans(bans)}))
		f.close()


func ban(nick: String, reason: String) -> void:
	var bans: Dictionary = _bans_read()["bans"]
	if bans.has(nick):
		return
	bans[nick] = {"reason": reason, "at": Time.get_datetime_string_from_system()}
	_bans_write(bans)
	banned.emit(nick, reason)
	if nick == Game.username or nick == Game.user_id:
		_kick_local(reason)


func unban_all_local() -> void:
	var bans: Dictionary = _bans_read()["bans"]
	bans.erase(Game.username)
	bans.erase(Game.user_id)
	_bans_write(bans)


func tamper_found() -> void:
	ban(Game.username, "Профиль изменён сторонней программой")


func is_banned() -> String:
	var bans: Dictionary = _bans_read()["bans"]
	for key in [Game.username, Game.user_id]:
		if bans.has(key):
			return str(bans[key]["reason"])
	return ""


func check_ban_screen() -> void:
	var reason := is_banned()
	if reason != "":
		_show_ban_screen(reason)


func _kick_local(reason: String) -> void:
	Game.go_to_login()
	await get_tree().process_frame
	await get_tree().process_frame
	_show_ban_screen(reason)


func _show_ban_screen(reason: String) -> void:
	if ban_screen and is_instance_valid(ban_screen):
		return
	ban_screen = CanvasLayer.new()
	ban_screen.layer = 200
	get_tree().current_scene.add_child(ban_screen)
	var dim := ColorRect.new()
	dim.color = Color(0.25, 0.02, 0.02, 0.94)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	ban_screen.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ban_screen.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	var title := Label.new()
	title.text = "⛔ ВЫ ЗАБАНЕНЫ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(1, 0.35, 0.3))
	box.add_child(title)
	var r := Label.new()
	r.text = "Причина: %s" % reason
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_theme_font_size_override("font_size", 20)
	box.add_child(r)
	var hint := Label.new()
	hint.text = "Снятие бана: открой консоль (Ё/F1) и введи unban"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(1, 1, 1, 0.6)
	box.add_child(hint)


# ---------- наблюдение за скоростью ----------
func watch(node: Node, nick: String) -> void:
	watchers.append({"node": node, "nick": nick, "accum": 0.0})


func unwatch(node: Node) -> void:
	for w in watchers.duplicate():
		if not is_instance_valid(w["node"]) or w["node"] == node:
			watchers.erase(w)


func _process(delta: float) -> void:
	# симулятор рантайм-чита (для проверки античита командой cheat_speed)
	if self_cheat_t > 0.0:
		self_cheat_t -= delta
		var p = get_tree().get_first_node_in_group("player")
		if p and is_instance_valid(p):
			p.velocity.x = 30.0
			p.velocity.z = 0.0
	# монитор скорости всех наблюдаемых (страйки, не мгновенный бан)
	for w in watchers:
		if not is_instance_valid(w["node"]):
			continue
		var n: Node = w["node"]
		if not ("velocity" in n):
			continue
		if n is Player and n.dash_cd > 1.5:
			w["accum"] = 0.0
			continue
		var speed: float = Vector2(n.velocity.x, n.velocity.z).length()
		if speed > SPEED_LIMIT:
			w["accum"] += delta
			if w["accum"] >= SPEED_GRACE:
				w["accum"] = 0.0
				_speed_strike(w["nick"], speed)
		else:
			w["accum"] = maxf(w["accum"] - delta * 2.0, 0.0)
	# периодические проверки: отчёт watchdog'а, выплаты, профиль, heartbeat
	poll_t -= delta
	if poll_t <= 0.0:
		poll_t = POLL_INTERVAL
		watchers = watchers.filter(func(w): return is_instance_valid(w["node"]))
		# реестр выплат подделан -> бан
		if not Payouts.verify_sig():
			ban(Game.username, "Изменение реестра выплат FOCL Studio")
			return
		# заявки на вывод из студии
		var processed := Payouts.process_studio_requests()
		if processed > 0:
			print("[AC] обработано заявок на вывод: ", processed)
		_check_watchdog_report()
		# бан снят командой unban -> закрываем экран бана
		if ban_screen and is_instance_valid(ban_screen) and is_banned() == "":
			ban_screen.queue_free()
			ban_screen = null
		if Game.user_id != "" and not cutscene_guard():
			var reason := verify_profile_file()
			if reason != "":
				await get_tree().create_timer(0.6).timeout
				reason = verify_profile_file()
				if reason != "" and Time.get_ticks_msec() - Game.last_save_ms > 1500:
					ban(Game.username, reason)


func cutscene_guard() -> bool:
	# не проверяем файл сразу после собственных сохранений
	return Time.get_ticks_msec() - Game.last_save_ms < 1500


## Скорость - это МОЖЕТ БЫТЬ особенность игры: сперва предупреждения,
## бан только после серии подозрений подряд.
func _speed_strike(nick: String, speed: float) -> void:
	var n := int(strikes.get(nick, 0)) + 1
	strikes[nick] = n
	if n >= SPEED_STRIKES_TO_BAN:
		strikes[nick] = 0
		ban(nick, "SpeedHack (%d ед/с, %d предупреждений до этого)" % [int(speed), n - 1])
	else:
		suspected.emit(nick, "⚠ %s: неестественная скорость (%d/%d) - вдруг это фича игры?" % [nick, n, SPEED_STRIKES_TO_BAN])


## Внешний watchdog (отдельный файл-процесс) ищет инжекты в процесс игры.
func _spawn_watchdog() -> void:
	var script_path := ProjectSettings.globalize_path("res://anticheat/watchdog.py")
	if not FileAccess.file_exists(script_path):
		return
	var exit_code := OS.execute("python", ["--version"], [], true)
	if exit_code != 0:
		print("[AC] python не найден - внешний watchdog не запущен (демо-режим)")
		return
	var pid := OS.create_process("python", [script_path, "--pid", str(OS.get_process_id()), "--user-dir", OS.get_user_data_dir()])
	if pid > 0:
		watchdog_active = true
		print("[AC] внешний watchdog запущен (pid %d) - сканирует процесс на инжекты" % pid)


func _check_watchdog_report() -> void:
	# отчёт watchdog'а: инъекция в процесс игры -> бан
	if FileAccess.file_exists(REPORT_PATH):
		var f := FileAccess.open(REPORT_PATH, FileAccess.READ)
		var data = JSON.parse_string(f.get_as_text())
		f.close()
		if data is Dictionary and data.get("type", "") == "injection":
			var mods: Array = data.get("modules", [])
			if mods.size() > 0:
				ban(Game.username, "Инъекция в процесс игры: %s" % str(mods[0]))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(REPORT_PATH))
			return
	# heartbeat: если watchdog был запущен и его убили во время игры
	if watchdog_active and FileAccess.file_exists(WATCHDOG_HB_PATH):
		var f2 := FileAccess.open(WATCHDOG_HB_PATH, FileAccess.READ)
		var hb = JSON.parse_string(f2.get_as_text())
		f2.close()
		if hb is Dictionary:
			var age := Time.get_unix_time_from_system() - float(hb.get("hb", 0))
			if age > WATCHDOG_HB_TIMEOUT and not FileAccess.file_exists(WATCHDOG_HB_PATH + ".dead"):
				print("[AC] watchdog молчит %.0f с - подозрение на отключение защиты" % age)


func _on_focls_changed(v: int) -> void:
	var delta := v - last_focls
	last_focls = v
	if delta > FOC_JUMP_LIMIT:
		print("[AC] JUMP DETECTED -> ban")
		ban(Game.username, "Накрутка валюты (+%d Focls за раз)" % delta)
