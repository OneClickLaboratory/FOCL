extends PlaceBase
## Универсальный хост игр из FOCL Studio: небо, игрок, HUD, меню - платформенные,
## а код автора запускается дочерним узлом с песочницей (custom_game.gd + api).

const CustomAPI := preload("res://scripts/custom_api.gd")

var user_node: Node


func _ready() -> void:
	super()
	var entry := Game.custom_entry(Game.current_custom_id)
	if entry.is_empty():
		show_toast("Игра не найдена или заблокирована политикой")
		return
	var script = load(entry["script"])
	if script == null or not script.can_instantiate():
		show_toast("Скрипт игры не загрузился")
		return
	var user = script.new()
	user.api = CustomAPI.new()
	user.api.place = self
	user.api.info = {"id": entry["id"], "name": entry["name"], "author": entry.get("author", "?")}
	user_node = user
	add_child(user)
