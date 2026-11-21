extends RefCounted
## Безопасный API для игр из FOCL Studio.
## Это ЕДИНСТВЕННЫЙ способ влиять на мир: никакого Focls, файлов, движка,
## доступа к узлам платформы. Ключи и значения place_data sanitize'ятся.

var place  # CustomPlace
var info: Dictionary = {}  # {id, name, author}


func place_id() -> String:
	return str(info.get("id", ""))


func place_name() -> String:
	return str(info.get("name", ""))


func author() -> String:
	return str(info.get("author", ""))


func add_box(pos: Vector3, size: Vector3, color: Color) -> void:
	place.add_box(pos, size, color)


func add_visual_box(pos: Vector3, size: Vector3, color: Color) -> void:
	place.add_visual_box(place, size, pos, color)


func add_sign(text: String, pos: Vector3) -> void:
	if text.length() > 60:
		text = text.substr(0, 60)
	place.add_sign(text, pos)


func add_light(pos: Vector3, color: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = clampf(energy, 0.0, 4.0)
	l.omni_range = 22.0
	place.add_child(l)


func set_spawn(pos: Vector3) -> void:
	place.spawn_point = Vector3(
		clampf(pos.x, -200.0, 200.0),
		clampf(pos.y, -50.0, 200.0),
		clampf(pos.z, -200.0, 200.0))


func show_toast(text: String) -> void:
	if text.length() > 80:
		text = text.substr(0, 80)
	place.show_toast(text)


func has_player() -> bool:
	return place.player != null and is_instance_valid(place.player) and not place.player.dead


func player_position() -> Vector3:
	if has_player():
		return place.player.global_position
	return Vector3.ZERO


## Данные твоей игры (сохраняются в профиле игрока).
## Ключ: латиница/цифры/_ до 24 символов. Значение: число/строка/bool.
func set_data(key: String, value) -> bool:
	if not _key_ok(key):
		return false
	if not (value is int or value is float or value is String or value is bool):
		return false
	if value is String and value.length() > 200:
		return false
	if (value is int or value is float) and absf(float(value)) > 1000000000.0:
		return false
	Game.set_place_data(key, value)
	return true


func get_data(key: String, default: Variant = null) -> Variant:
	if not _key_ok(key):
		return default
	return Game.get_place_data(key, default)


func _key_ok(key: String) -> bool:
	if key.length() < 1 or key.length() > 24:
		return false
	for c in key:
		if not (c in "abcdefghijklmnopqrstuvwxyz0123456789_"):
			return false
	return true
