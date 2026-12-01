extends Node
## Глобальное состояние: профиль, валюта Focls, магазин, время суток.

signal focls_changed(value: int)
signal time_changed(hours: float)
signal item_purchased(id: String)
signal chat_added(nick: String, text: String, kind: String)

const MENU_SCENE := "res://scenes/main_menu.tscn"
const LOGIN_SCENE := "res://scenes/login.tscn"

# Чтобы добавить плейс - просто добавь запись сюда.
const PLACES := [
	{
		"id": "parkour",
		"name": "Sky Parkour",
		"genre": "Паркур • Одиночный",
		"desc": "Прыгай по платформам в небе, избегай красных блоков и добегай до финиша за Focls. В магазине площадки продаётся ковёр-самолёт - купи и летай (F).",
		"scene": "res://scenes/places/parkour.tscn",
	},
	{
		"id": "zombies",
		"name": "Зомби-Выживание 2.0",
		"genre": "Экшн • Волны и база",
		"desc": "Два режима: классические волны или база - добывай черепки на кристаллах, строй стены, турели и дронов, ставь мины. Пассы, броня, криты, комбо, кровавая луна и боссы с яростью.",
		"scene": "res://scenes/places/zombies.tscn",
	},
	{
		"id": "casino",
		"name": "Казино «Золотой Фокус»",
		"genre": "Казино • Минигеймы",
		"desc": "Арт-деко зал: рулетка, колесо фортуны, слоты и кости. Ставки Focls, рекорд выигрыша сохраняется. Собирай фишки и коктейли (E), используй (V), купи VIP-корону.",
		"scene": "res://scenes/places/casino.tscn",
	},
]

const SHOP_ITEMS := [
	{"id": "skin_blue", "name": "Синий скин", "slot": "body", "price": 0, "color": Color(0.2, 0.45, 0.9)},
	{"id": "skin_red", "name": "Красный скин", "slot": "body", "price": 50, "color": Color(0.9, 0.2, 0.2)},
	{"id": "skin_green", "name": "Зелёный скин", "slot": "body", "price": 50, "color": Color(0.2, 0.75, 0.3)},
	{"id": "skin_purple", "name": "Фиолетовый скин", "slot": "body", "price": 100, "color": Color(0.6, 0.3, 0.85)},
	{"id": "skin_black", "name": "Чёрный скин", "slot": "body", "price": 150, "color": Color(0.12, 0.12, 0.14)},
	{"id": "skin_gold", "name": "Золотой скин", "slot": "body", "price": 250, "color": Color(1.0, 0.78, 0.2)},
	{"id": "hat_cap", "name": "Кепка", "slot": "hat", "price": 100, "color": Color(0.2, 0.5, 0.85)},
	{"id": "hat_top", "name": "Цилиндр", "slot": "hat", "price": 150, "color": Color(0.1, 0.1, 0.12)},
	{"id": "hat_wizard", "name": "Шляпа мага", "slot": "hat", "price": 300, "color": Color(0.45, 0.25, 0.7)},
	{"id": "hat_crown", "name": "Корона", "slot": "hat", "price": 500, "color": Color(1.0, 0.82, 0.25)},
	{"id": "cape_fire", "name": "Плащ огня", "slot": "cape", "price": 250, "color": Color(0.9, 0.3, 0.1)},
	{"id": "cape_shadow", "name": "Плащ тени", "slot": "cape", "price": 400, "color": Color(0.15, 0.15, 0.2)},
	{"id": "glasses_star", "name": "Очки звёзды", "slot": "glasses", "price": 120, "color": Color(0.4, 0.9, 1.0)},
	{"id": "glasses_ninja", "name": "Маска ниндзя", "slot": "glasses", "price": 200, "color": Color(0.1, 0.1, 0.12)},
]

var user_id := "guest"
var username := "Гость"
var focls := 0
var owned: Array = ["skin_blue"]
var equipped := "skin_blue"
var item_catalog: Array = []
var items_owned: Array = []
var place_data: Dictionary = {}
var current_place_id := ""
var last_save_ms := 0
# Админ платформы (демо): кнопка P - Ban-hammer.
var is_admin := true

# Чат, друзья, косметика (шмот)
var chat_log: Array = []
var friends: Array = []
var equipped_cos: Dictionary = {}
var studio_cosmetics: Array = []

# Игры из FOCL Studio приходят "с сервера" (сейчас - папка user://games,
# потом - HTTP): платформа не содержит пользовательских игр в своём коде.
const GameHub := preload("res://scripts/game_hub.gd")
const Payouts := preload("res://scripts/payouts.gd")
var server_games: Array = []
var current_custom_id := ""


func _ready() -> void:
	refresh_server_games()


## Подтянуть каталог игр и косметику с "сервера".
func refresh_server_games() -> void:
	server_games = GameHub.fetch_games()
	studio_cosmetics = GameHub.fetch_cosmetics()
	print("[Hub] игр с сервера: ", server_games.size(), ", шмота: ", studio_cosmetics.size())


## Встроенные площадки + игры сообщества.
func all_places() -> Array:
	return PLACES + server_games


## Полный каталог магазина: встроенный шмот + косметика из FOCL Studio.
func shop_catalog() -> Array:
	return SHOP_ITEMS + studio_cosmetics


# ---------- чат ----------
func add_chat(nick: String, text: String, kind := "say") -> void:
	chat_log.append({"nick": nick, "text": text, "kind": kind})
	if chat_log.size() > 60:
		chat_log.pop_front()
	chat_added.emit(nick, text, kind)


# ---------- друзья ----------
func add_friend(nick: String) -> bool:
	nick = nick.strip_edges()
	if nick == "" or nick.length() > 24 or nick == username or friends.has(nick):
		return false
	friends.append(nick)
	save()
	return true


func remove_friend(nick: String) -> void:
	friends.erase(nick)
	save()


## Онлайн друзей - живой, но стабильный в течение минуты (демо без сервера).
func friend_online(nick: String) -> bool:
	var minute := int(Time.get_unix_time_from_system() / 60.0)
	return absi(hash(nick + str(minute))) % 3 != 0


# ---------- косметика (шмот): слоты hat / cape / glasses / body ----------
func wear_cosmetic(slot: String, id: String) -> bool:
	var item := cos_def(id)
	if item.is_empty() or str(item["slot"]) != slot or not owned.has(id):
		return false
	equipped_cos[slot] = id
	save()
	return true


func unwear_cosmetic(slot: String) -> void:
	equipped_cos.erase(slot)
	save()


func cos_def(id: String) -> Dictionary:
	for item in shop_catalog():
		if item["id"] == id:
			return item
	return {}


func cosmetic_colors() -> Dictionary:
	var colors := {}
	for item in shop_catalog():
		colors[item["id"]] = item["color"]
	return colors


func custom_entry(id: String) -> Dictionary:
	for e in server_games:
		if e["id"] == id:
			return e
	return {}

var time_of_day := 14.0
var show_fps := false
var console_open := false
var pause_open := false
var shop_open := false
var dialog_open := false
var chat_open := false
var payment_open := false
var pin_hash := ""
var admin_open := false

# Откуда играет игрок: keyboard / touch / gamepad (определяется автоматически)
var input_device := "keyboard"
var pad_fire := false


func is_ui_blocked() -> bool:
	return console_open or pause_open or shop_open or dialog_open or chat_open or payment_open or admin_open


func _update_input_device() -> void:
	var old := input_device
	if DisplayServer.is_touchscreen_available():
		input_device = "touch"
	elif Input.get_connected_joypads().size() > 0:
		input_device = "gamepad"
	else:
		input_device = "keyboard"
	if old != input_device:
		print("[Input] устройство: ", input_device)


func _ready() -> void:
	_update_input_device()
	Input.joy_connection_changed.connect(func(_i, conn):
		_update_input_device()
		add_chat("⚙ Система", ("Геймпад подключён: " + str(conn.name)) if conn.connected else "Геймпад отключён", "system"))
	refresh_server_games()


# ---------- профиль ----------
func _save_path() -> String:
	return "user://profile_%s.json" % user_id.validate_filename()


func load_profile(id: String, display_name: String) -> void:
	user_id = id
	username = display_name
	focls = 100
	owned = ["skin_blue"]
	equipped = "skin_blue"
	item_catalog = []
	items_owned = []
	place_data = {}
	friends = []
	equipped_cos = {}
	var path := _save_path()
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		var raw = JSON.parse_string(f.get_as_text())
		f.close()
		var data = null
		if raw is Dictionary and raw.has("sig"):
			if str(raw["sig"]) == Anticheat.sign_payload(raw.get("data", {})):
				data = raw.get("data", {})
		elif raw is Dictionary and raw.has("focls"):
			data = raw  # старый формат без подписи - тихо мигрируем
		if data is Dictionary:
			focls = int(data.get("focls", focls))
			owned = data.get("owned", owned)
			equipped = str(data.get("equipped", equipped))
			items_owned = data.get("items", data.get("game_items", items_owned))
			place_data = data.get("place_data", {})
			friends = data.get("friends", friends)
			equipped_cos = data.get("cos", equipped_cos)
		else:
			Anticheat.tamper_found()
	var paid := Payouts.claim_for(username)
	if paid > 0:
		focls += paid
		print("[Hub] выплата FOCL Studio: +%d Focls" % paid)
	focls_changed.emit(focls)


func save() -> void:
	var payload := {"focls": focls, "owned": owned, "equipped": equipped, "items": items_owned, "place_data": place_data, "friends": friends, "cos": equipped_cos, "pin_hash": pin_hash}
	var f := FileAccess.open(_save_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"data": payload, "sig": Anticheat.sign_payload(payload)}))
		f.close()
	last_save_ms = Time.get_ticks_msec()


# ---------- Focls / магазин ----------
func add_focls(amount: int) -> void:
	focls += amount
	save()
	focls_changed.emit(focls)


func item_by_id(id: String) -> Dictionary:
	for item in SHOP_ITEMS:
		if item["id"] == id:
			return item
	return {}


func buy(id: String) -> bool:
	var item := cos_def(id)
	if item.is_empty() or owned.has(id) or focls < int(item["price"]):
		return false
	focls -= int(item["price"])
	owned.append(id)
	# роялти: 60% автору шмота из FOCL Studio (нельзя обойти - начисление здесь)
	if item.get("studio", false) and str(item.get("author", "")) != "":
		Payouts.credit(str(item["author"]), Payouts.royalty(int(item["price"])))
	save()
	focls_changed.emit(focls)
	return true


func equip(id: String) -> void:
	if owned.has(id):
		equipped = id
		save()


func equipped_color() -> Color:
	var item := item_by_id(equipped)
	return item["color"] if not item.is_empty() else Color(0.2, 0.45, 0.9)


# ---------- игровые товары (API для креаторов) ----------
## Креатор объявляет товары в своём плейсе: переопредели PlaceBase.shop_items()
## или вызывай Game.define_item({...}) из кода плейса. Покупки хранятся в профиле.
## Поля товара: id (ключ), name, price (Focls), desc, color, place (ставится сам).

func define_item(item: Dictionary) -> void:
	var it := item.duplicate()
	if str(it.get("id", "")) == "":
		push_warning("define_item: у товара должен быть id")
		return
	it["name"] = str(it.get("name", it["id"]))
	it["price"] = int(it.get("price", 0))
	it["place"] = str(it.get("place", current_place_id))
	for i in item_catalog.size():
		if str(item_catalog[i]["id"]) == it["id"]:
			item_catalog[i] = it
			return
	item_catalog.append(it)


func item_def(id: String) -> Dictionary:
	for item in item_catalog:
		if str(item["id"]) == id:
			return item
	return {}


func items_for_place(place_id: String) -> Array:
	var res: Array = []
	for item in item_catalog:
		if str(item["place"]) == place_id:
			res.append(item)
	return res


func has_item(id: String) -> bool:
	return items_owned.has(id)


func buy_item(id: String) -> bool:
	var item := item_def(id)
	if item.is_empty() or items_owned.has(id) or focls < int(item["price"]):
		return false
	focls -= int(item["price"])
	items_owned.append(id)
	save()
	focls_changed.emit(focls)
	item_purchased.emit(id)
	return true


# ---------- данные плейсов (API для креаторов) ----------
## Хранилище твоего плейса (рекорды, прогресс) - сохраняется в профиле игрока.
## Ключи действуют в пределах текущего плейса.

func set_place_data(key: String, value: Variant) -> void:
	if current_place_id == "":
		return
	if not place_data.has(current_place_id):
		place_data[current_place_id] = {}
	place_data[current_place_id][key] = value
	save()


func get_place_data(key: String, default: Variant = null) -> Variant:
	return place_data.get(current_place_id, {}).get(key, default)


# ---------- витрина платформы (для главного меню) ----------
## Живой, но стабильный в течение минуты счётчик игроков на площадке.
func place_online(place_id: String) -> int:
	var minute := int(Time.get_unix_time_from_system() / 60.0)
	var h: int = absi(hash(place_id + str(minute)))
	return 140 + h % 460


func total_online() -> int:
	var n := 0
	for p in PLACES:
		n += place_online(p["id"])
	return n + 1  # ты тоже онлайн


## Чужая статистика плейса (для страницы игры в витрине).
func place_record(place_id: String, key: String, default: Variant = null) -> Variant:
	return place_data.get(place_id, {}).get(key, default)


func get_player_names() -> Array:
	# Сейчас только локальный игрок. Когда появится мультиплеер - добавь сюда остальных.
	return [username]


# ---------- время ----------
func set_time(hours: float) -> void:
	time_of_day = clampf(hours, 0.0, 24.0)
	time_changed.emit(time_of_day)


# ---------- сцены ----------
func go_to_place(place_id: String) -> void:
	for p in all_places():
		if p["id"] == place_id:
			current_place_id = place_id
			current_custom_id = place_id if p.get("custom", false) else ""
			pause_open = false
			shop_open = false
			dialog_open = false
			payment_open = false
			get_tree().change_scene_to_file(p["scene"])
			return


func go_to_menu() -> void:
	_leave_place()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(MENU_SCENE)


func go_to_login() -> void:
	_leave_place()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(LOGIN_SCENE)


func _leave_place() -> void:
	pause_open = false
	shop_open = false
	dialog_open = false
	payment_open = false
	current_place_id = ""
	current_custom_id = ""
