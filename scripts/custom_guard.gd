extends RefCounted
## Политика безопасности пользовательских игр (FOCL Studio).
## Один и тот же список запрещённого и один и тот же хеш FNV-1a(32)
## реализованы в Rust-студии (studio/src/main.rs) - держи их синхронными.

const FORBIDDEN := [
	"FileAccess", "DirAccess", "OS.", "Engine", "ProjectSettings",
	"ResourceLoader", "Resource", "ClassDB", "GDScript", "Script",
	"Object", "PackedScene", "SceneTree", "Viewport",
	"add_focls", "Anticheat", "Game.",
	"focls",  # донат-валюта недоступна пользовательским играм (регистронезависимо)
	"get_tree(", "get_parent(", "get_node(", "get_child(", "add_child(",
	"queue_free", ".free(", "set_script", "load(", "preload(", ".new(",
	"change_scene", "call(", "callv(", "set(", "get(", "connect(",
	"await ", "Input.", "static var",
]

const MAX_LINES := 400
const MAX_BYTES := 30000
const GAME_BASE := "extends \"res://scripts/custom_game.gd\""


## FNV-1a (32 бита) - совпадает с реализацией в Rust.
static func fnv32(text: String) -> int:
	var h := 2166136261
	var bytes := text.to_utf8_buffer()
	for b in bytes:
		h = (h ^ b) & 0xFFFFFFFF
		h = (h * 16777619) & 0xFFFFFFFF
	return h


## Список нарушений политики: "строка N: ...". Пустой = код чист.
static func validate_script(text: String) -> PackedStringArray:
	var errs := PackedStringArray()
	if text.to_utf8_buffer().size() > MAX_BYTES:
		errs.append("файл больше 30 КБ")
	var lines := text.split("\n")
	if lines.size() > MAX_LINES:
		errs.append("файл длиннее %d строк" % MAX_LINES)
	var first := ""
	for i in lines.size():
		var l: String = lines[i]
		var stripped := l.strip_edges()
		if stripped == "" or stripped.begins_with("#"):
			continue  # комментарии не исполняются - их не проверяем
		var ln := i + 1
		if first == "":
			first = stripped
		var low := l.to_lower()
		for token in FORBIDDEN:
			if token == "focls":
				if low.contains("focls"):
					errs.append("строка %d: запрещено упоминание focls (донат-валюта)" % ln)
			elif l.contains(token):
				errs.append("строка %d: запрещено %s" % [ln, token])
	if first != GAME_BASE:
		errs.append("первая строка кода должна быть: %s" % GAME_BASE)
	return errs
