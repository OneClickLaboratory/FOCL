extends RefCounted
## GameHub - центр распространения игр платформы FOCL.
## Сейчас "сервер" - папка user://games (локальный кэш), потом заменится
## на HTTP-запросы: метод fetch_games() - единственная точка загрузки.
## Игры НИКОГДА не лежат в коде платформы: только реестр + песочница.

const CustomGuard := preload("res://scripts/custom_guard.gd")

const GAMES_DIR := "user://games"
const REGISTRY_PATH := "user://games/registry.jsonl"


## Загрузить каталог игр "с сервера". Возвращает валидированные записи.
## Каждая запись: {id, name, author, desc, script, hash, scene:"custom_place"}
static func fetch_games() -> Array:
	var out: Array = []
	var f := FileAccess.open(REGISTRY_PATH, FileAccess.READ)
	if f == null:
		return out
	var re := RegEx.new()
	re.compile("^[a-z0-9_]{3,24}$")
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var e = JSON.parse_string(line)
		if not (e is Dictionary):
			continue
		var game := _validate_entry(e, re)
		if not game.is_empty():
			out.append(game)
		else:
			print("[Hub] игра отклонена политикой: ", str(e.get("id", "?")))
	f.close()
	return out


## Полный аудит всех игр реестра (для кнопки "обновить").
static func audit() -> Dictionary:
	var ok := 0
	var rejected := 0
	for g in fetch_games():
		ok += 1
	var total := 0
	var f := FileAccess.open(REGISTRY_PATH, FileAccess.READ)
	if f:
		while not f.eof_reached():
			var line := f.get_line().strip_edges()
			if line != "":
				total += 1
		f.close()
	rejected = total - ok
	return {"total": total, "ok": ok, "rejected": rejected}


static func _validate_entry(e: Dictionary, re: RegEx) -> Dictionary:
	var id := str(e.get("id", ""))
	var script_path := str(e.get("script", ""))
	# путь скрипта - только внутри каталога игр (не res://, не произвольный)
	if re.search(id) == null or not script_path.begins_with(GAMES_DIR + "/"):
		return {}
	if not script_path.ends_with("/place.gd"):
		return {}
	if not FileAccess.file_exists(script_path):
		return {}
	var sf := FileAccess.open(script_path, FileAccess.READ)
	var text := sf.get_as_text()
	sf.close()
	if CustomGuard.fnv32(text) != int(e.get("hash", -1)):
		return {}
	var errs := CustomGuard.validate_script(text)
	if errs.size() > 0:
		return {}
	return {
		"id": id,
		"name": str(e.get("name", id)),
		"author": str(e.get("author", "?")),
		"desc": str(e.get("desc", "")),
		"script": script_path,
		"scene": "res://scenes/custom_place.tscn",
		"custom": true,
	}


## Абсолютный путь каталога игр (для FOCL Studio).
static func games_dir_abs() -> String:
	return OS.get_user_data_dir().path_join("games")


## Косметика (шмот), созданная в FOCL Studio: user://games/cosmetics.jsonl
static func fetch_cosmetics() -> Array:
	var out: Array = []
	var f := FileAccess.open("user://games/cosmetics.jsonl", FileAccess.READ)
	if f == null:
		return out
	var slots := ["body", "hat", "cape", "glasses"]
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var e = JSON.parse_string(line)
		if not (e is Dictionary):
			continue
		var slot := str(e.get("slot", ""))
		var price := int(e.get("price", -1))
		if not (slot in slots) or price < 0 or price > 10000:
			continue
		var cname := str(e.get("name", ""))
		if cname == "" or cname.length() > 32:
			continue
		var col := Color.from_string(str(e.get("color", "#ffffff")), Color.WHITE)
		out.append({
			"id": str(e.get("id", "")),
			"name": cname,
			"slot": slot,
			"color": col,
			"price": price,
			"studio": true,
		})
	f.close()
	return out
