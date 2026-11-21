class_name Player
extends CharacterBody3D
## Персонаж в стиле Roblox: ходьба (WASD/стрелки), прыжок (Пробел),
## камера от третьего лица (ПКМ - вращение, колесо - зум).

signal died
signal flying_changed(on: bool)
signal hp_changed(hp: float, max_hp: float)
signal dashed
signal inventory_changed
signal slot_selected(index: int)
signal item_used(id: String)
signal drop_requested(id: String, count: int)

const SPEED := 9.0
const FLY_SPEED := 14.0
const ACCEL := 60.0
const JUMP_VELOCITY := 10.5
const GRAVITY := 28.0
const RESPAWN_TIME := 2.0
const DASH_CD := 2.0
const JETPACK_FUEL_MAX := 3.0
const HAMMER_CD := 0.7

const CharModel := preload("res://scripts/char_model.gd")

var spawn_position := Vector3(0, 2, 0)
var dead := false
var flying := false
var fly_time := 0.0
var max_hp := 100.0
var hp := 100.0
var respawn_enabled := true

const INV_SIZE := 8
var inventory_enabled := false
var inv_selected := 0
var inv_slots: Array = [{}, {}, {}, {}, {}, {}, {}, {}]

# Камера: Shift - блокировка камеры (мышь захвачена без зажатия ПКМ).
var camera_locked := false
# Рывок на Q: включи dash_enabled в своём плейсе.
var dash_enabled := false
var dash_cd := 0.0
var last_move_dir := Vector3.FORWARD

# Модификаторы от предметов креатора (амулеты и т.п.)
var speed_mult := 1.0
var jump_mult := 1.0
# Джетпак: включи jetpack_enabled; Пробел в воздухе - тяга, топливо копится на земле.
var jetpack_enabled := false
var jetpack_fuel := JETPACK_FUEL_MAX
# Принудительный вид от первого лица (например, шутер в плейсе).
var force_first_person := false

# Мобильное управление: джойстик (TouchUI) пишет сюда движение,
# свайп камеры - через apply_look(). Клавиатура работает параллельно.
var touch_move := Vector2.ZERO

# Ban-hammer для админа: P - взять/убрать, ЛКМ - ударить (кто попал - забанен).
var hammer_active := false
var hammer_cd := 0.0
var hammer_model: Node3D

var parts: Dictionary

var yaw := 0.0
var pitch := -0.35
var zoom := 9.0

var model: Node3D
var left_leg: Node3D
var right_leg: Node3D
var left_arm: Node3D
var right_arm: Node3D
var cam_rig: Node3D
var cam_pitch: Node3D
var spring: SpringArm3D
var camera: Camera3D
var walk_phase := 0.0


func _ready() -> void:
    add_to_group("player")
    var col := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.4
    cap.height = 2.0
    col.shape = cap
    col.position.y = 1.0
    add_child(col)
    _build_model()
    _build_camera()


func _box(parent: Node, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.7
    bm.material = mat
    mi.mesh = bm
    mi.position = pos
    parent.add_child(mi)
    return mi


func _pivot(parent: Node, pos: Vector3) -> Node3D:
    var n := Node3D.new()
    n.position = pos
    parent.add_child(n)
    return n


func _build_model() -> void:
    model = Node3D.new()
    add_child(model)
    parts = CharModel.build(model, Game.equipped_color())
    left_arm = parts["left_arm"]
    right_arm = parts["right_arm"]
    left_leg = parts["left_leg"]
    right_leg = parts["right_leg"]
    CharModel.apply_cosmetics(model, Game.equipped_cos, Game.cosmetic_colors())
    var nick := CharModel.nick_label(Game.username)
    model.add_child(nick)


## Надел шмот в магазине - пересобираем персонажа.
func rebuild_model() -> void:
    for c in model.get_children():
        c.queue_free()
    _build_model()


func _build_camera() -> void:
    cam_rig = Node3D.new()
    cam_rig.top_level = true
    add_child(cam_rig)
    cam_pitch = Node3D.new()
    cam_rig.add_child(cam_pitch)
    spring = SpringArm3D.new()
    spring.spring_length = zoom
    spring.margin = 0.3
    spring.add_excluded_object(get_rid())
    cam_pitch.add_child(spring)
    camera = Camera3D.new()
    camera.current = true
    camera.fov = 70.0
    spring.add_child(camera)
    _update_camera()


## Мобильное управление: свайп камеры (TouchUI вызывает на каждый драг).
func apply_look(rel: Vector2) -> void:
    if dead:
        return
    yaw -= rel.x * 0.004
    pitch = clampf(pitch - rel.y * 0.004, -1.3, 0.6)


func _update_camera() -> void:
    cam_rig.global_position = global_position + Vector3(0, 1.8, 0)
    cam_rig.rotation.y = yaw
    cam_pitch.rotation.x = pitch
    spring.spring_length = zoom
    # вид от первого лица: колесиком приблизил до упора (или плейс принудительно включил)
    model.visible = not (zoom <= 0.6 or force_first_person)


# ---------- полёт (общая возможность; креатор включает через set_flying) ----------
func set_flying(on: bool) -> void:
    if on == flying or dead:
        return
    flying = on
    if on:
        velocity.y = maxf(velocity.y, 3.0)
    else:
        model.position.y = 0.0
    flying_changed.emit(on)


# ---------- рывок (общая возможность; креатор включает dash_enabled) ----------
func _do_dash() -> void:
    dash_cd = DASH_CD
    var d := last_move_dir if last_move_dir.length() > 0.1 else Vector3(-sin(yaw), 0, -cos(yaw))
    velocity.x += d.x * 15.0
    velocity.z += d.z * 15.0
    dashed.emit()


# ---------- ban-hammer (админ: P - взять/убрать, ЛКМ - удар) ----------
func _toggle_hammer() -> void:
    hammer_active = not hammer_active
    if hammer_model:
        hammer_model.queue_free()
        hammer_model = null
    if not hammer_active:
        return
    hammer_model = Node3D.new()
    right_arm.add_child(hammer_model)
    var handle := MeshInstance3D.new()
    var hm := BoxMesh.new()
    hm.size = Vector3(0.1, 0.95, 0.1)
    var hmat := StandardMaterial3D.new()
    hmat.albedo_color = Color(0.45, 0.3, 0.16)
    hm.material = hmat
    handle.mesh = hm
    handle.position = Vector3(0, -0.55, 0)
    hammer_model.add_child(handle)
    var head_m := MeshInstance3D.new()
    var dm := BoxMesh.new()
    dm.size = Vector3(0.54, 0.36, 0.36)
    var dmat := StandardMaterial3D.new()
    dmat.albedo_color = Color(1.0, 0.82, 0.25)
    dmat.emission_enabled = true
    dmat.emission = Color(1.0, 0.8, 0.3)
    dmat.emission_energy_multiplier = 0.5
    dm.material = dmat
    head_m.mesh = dm
    head_m.position = Vector3(0, -1.0, 0)
    hammer_model.add_child(head_m)


func _hammer_swing() -> void:
    hammer_cd = HAMMER_CD
    var tw := create_tween()
    tw.tween_property(right_arm, "rotation:x", -2.3, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
    tw.tween_property(right_arm, "rotation:x", 0.0, 0.2)
    var cam: Camera3D = camera
    var from := cam.global_position
    var q := PhysicsRayQueryParameters3D.create(from, from + -cam.global_basis.z * 3.5)
    q.exclude = [get_rid()]
    var hit := get_world_3d().direct_space_state.intersect_ray(q)
    if hit and hit["collider"].get("nick") != null:
        Anticheat.ban(str(hit["collider"].get("nick")), "Ban-hammer")


# ---------- здоровье (общая система; креатор вызывает hurt/heal/set_max_hp) ----------
func set_max_hp(v: float) -> void:
    max_hp = maxf(v, 1.0)
    hp = minf(hp, max_hp)
    hp_changed.emit(hp, max_hp)


func heal(amount: float) -> void:
    if dead:
        return
    hp = minf(hp + amount, max_hp)
    hp_changed.emit(hp, max_hp)


func hurt(amount: float) -> void:
    if dead:
        return
    hp = maxf(hp - amount, 0.0)
    hp_changed.emit(hp, max_hp)
    if hp <= 0.0:
        die()


# ---------- инвентарь и хотбар (включи inventory_enabled в своём плейсе) ----------
## 8 слотов: {"id": ..., "count": ...} или {} для пустого. Предметы описываются
## через Game.define_item (имя и цвет берутся оттуда). Клавиши (когда включён):
## 1-8 - выбрать слот, V - использовать (сигнал item_used), G - выбросить
## (сигнал drop_requested - спавнит подборку на земле через PlaceBase).

func inventory_add(id: String, count := 1) -> bool:
    var left := count
    for s in inv_slots:
        if s.get("id", "") == id and int(s.get("count", 0)) < 99:
            var can: int = mini(99 - int(s["count"]), left)
            s["count"] = int(s["count"]) + can
            left -= can
            if left <= 0:
                break
    while left > 0:
        var idx := _inv_empty_slot()
        if idx < 0:
            break
        var put: int = mini(left, 99)
        inv_slots[idx] = {"id": id, "count": put}
        left -= put
    inventory_changed.emit()
    return left < count


func _inv_empty_slot() -> int:
    for i in inv_slots.size():
        if inv_slots[i].is_empty():
            return i
    return -1


func inventory_count(id: String) -> int:
    var n := 0
    for s in inv_slots:
        if s.get("id", "") == id:
            n += int(s.get("count", 0))
    return n


func inventory_remove(id: String, count := 1) -> bool:
    if inventory_count(id) < count:
        return false
    var left := count
    for i in range(inv_slots.size() - 1, -1, -1):
        var s: Dictionary = inv_slots[i]
        if s.get("id", "") == id:
            var take: int = mini(int(s["count"]), left)
            s["count"] = int(s["count"]) - take
            left -= take
            if int(s["count"]) <= 0:
                inv_slots[i] = {}
            if left <= 0:
                break
    inventory_changed.emit()
    return true


func inventory_select(i: int) -> void:
    if not inventory_enabled or i < 0 or i >= inv_slots.size():
        return
    inv_selected = i
    slot_selected.emit(i)
    inventory_changed.emit()


func inv_selected_id() -> String:
    return str(inv_slots[inv_selected].get("id", ""))


func inventory_use_selected(consume := true) -> void:
    var s: Dictionary = inv_slots[inv_selected]
    if s.is_empty():
        return
    var id := str(s["id"])
    if consume:
        inventory_remove(id, 1)
    item_used.emit(id)


func inventory_drop_selected() -> void:
    var s: Dictionary = inv_slots[inv_selected]
    if s.is_empty():
        return
    var id := str(s["id"])
    var count: int = int(s["count"])
    inv_slots[inv_selected] = {}
    inventory_changed.emit()
    drop_requested.emit(id, count)


func _unhandled_input(event: InputEvent) -> void:
    if Game.is_ui_blocked():
        return
    var ke := event as InputEventKey
    if ke != null and ke.pressed and not ke.echo and not dead:
        if ke.physical_keycode == KEY_SHIFT and not flying:
            camera_locked = not camera_locked
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if camera_locked else Input.MOUSE_MODE_VISIBLE
            get_viewport().set_input_as_handled()
        elif Game.is_admin and ke.physical_keycode == KEY_P:
            _toggle_hammer()
            get_viewport().set_input_as_handled()
        elif dash_enabled and ke.physical_keycode == KEY_Q and dash_cd <= 0.0:
            _do_dash()
            get_viewport().set_input_as_handled()
        elif inventory_enabled:
            var slot := -1
            match ke.physical_keycode:
                KEY_1: slot = 0
                KEY_2: slot = 1
                KEY_3: slot = 2
                KEY_4: slot = 3
                KEY_5: slot = 4
                KEY_6: slot = 5
                KEY_7: slot = 6
                KEY_8: slot = 7
            if slot >= 0:
                inventory_select(slot)
                get_viewport().set_input_as_handled()
            elif ke.physical_keycode == KEY_V:
                inventory_use_selected(true)
                get_viewport().set_input_as_handled()
            elif ke.physical_keycode == KEY_G:
                inventory_drop_selected()
                get_viewport().set_input_as_handled()
    var mb := event as InputEventMouseButton
    if mb:
        if mb.button_index == MOUSE_BUTTON_RIGHT:
            if not camera_locked:
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mb.pressed else Input.MOUSE_MODE_VISIBLE
        elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and hammer_active and hammer_cd <= 0.0:
            _hammer_swing()
        elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
            zoom = maxf(0.0, zoom - 0.6)
        elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            zoom = minf(20.0, zoom + 0.6)
    var mm := event as InputEventMouseMotion
    if mm and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        yaw -= mm.relative.x * 0.004
        pitch = clampf(pitch - mm.relative.y * 0.004, -1.3, 0.6)


func _physics_process(delta: float) -> void:
    var blocked := Game.is_ui_blocked()
    if blocked and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    elif not blocked and camera_locked and not dead and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    dash_cd = maxf(dash_cd - delta, 0.0)
    hammer_cd = maxf(hammer_cd - delta, 0.0)

    if flying:
        var up := 0.0
        if not dead and not blocked:
            up = float(_key(KEY_SPACE)) - float(_key(KEY_CTRL))
        velocity.y = move_toward(velocity.y, up * FLY_SPEED, ACCEL * delta)
        fly_time += delta
        model.position.y = sin(fly_time * 2.5) * 0.04  # лёгкое парение
    elif not is_on_floor():
        velocity.y -= GRAVITY * delta

    var input_dir := Vector2.ZERO
    if not dead and not blocked:
        input_dir.x = float(_key(KEY_D) or _key(KEY_RIGHT)) - float(_key(KEY_A) or _key(KEY_LEFT))
        input_dir.y = float(_key(KEY_S) or _key(KEY_DOWN)) - float(_key(KEY_W) or _key(KEY_UP))
        input_dir += touch_move
        if not flying and _key(KEY_SPACE) and is_on_floor():
            velocity.y = JUMP_VELOCITY * jump_mult
        # джетпак: держи Пробел в воздухе
        if jetpack_enabled and _key(KEY_SPACE) and not is_on_floor() and jetpack_fuel > 0.0 and not dead:
            velocity.y = minf(velocity.y + 30.0 * delta, 7.5)
            jetpack_fuel = maxf(jetpack_fuel - delta, 0.0)
    if jetpack_enabled and is_on_floor():
        jetpack_fuel = minf(JETPACK_FUEL_MAX, jetpack_fuel + 2.5 * delta)

    var dir := Vector3.ZERO
    if input_dir != Vector2.ZERO:
        dir = (Basis(Vector3.UP, yaw) * Vector3(input_dir.x, 0, input_dir.y)).normalized()
        last_move_dir = dir
    var speed := (FLY_SPEED if flying else SPEED) * speed_mult
    velocity.x = move_toward(velocity.x, dir.x * speed, ACCEL * delta)
    velocity.z = move_toward(velocity.z, dir.z * speed, ACCEL * delta)
    move_and_slide()

    _animate(delta, dir)
    _update_camera()

    if global_position.y < -40.0:
        die()


func _key(code: Key) -> bool:
    return Input.is_physical_key_pressed(code)


func _animate(delta: float, dir: Vector3) -> void:
    if dead:
        return
    if flying:
        left_leg.rotation.x = lerpf(left_leg.rotation.x, 1.35, 10.0 * delta)
        right_leg.rotation.x = lerpf(right_leg.rotation.x, 1.35, 10.0 * delta)
        left_arm.rotation.x = lerpf(left_arm.rotation.x, 0.45, 10.0 * delta)
        right_arm.rotation.x = lerpf(right_arm.rotation.x, 0.45, 10.0 * delta)
        return
    var speed := Vector2(velocity.x, velocity.z).length()
    if dir != Vector3.ZERO:
        model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), 14.0 * delta)
    walk_phase += delta * speed * 1.4
    var amp := clampf(speed / SPEED, 0.0, 1.0) * 0.9
    var swing := sin(walk_phase) * amp
    if is_on_floor():
        left_leg.rotation.x = swing
        right_leg.rotation.x = -swing
        left_arm.rotation.x = -swing
        right_arm.rotation.x = swing
    else:
        left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.3, 10.0 * delta)
        right_leg.rotation.x = lerpf(right_leg.rotation.x, -0.3, 10.0 * delta)
        left_arm.rotation.x = lerpf(left_arm.rotation.x, 2.6, 10.0 * delta)
        right_arm.rotation.x = lerpf(right_arm.rotation.x, 2.6, 10.0 * delta)


func die() -> void:
    if dead:
        return
    set_flying(false)
    dead = true
    died.emit()
    if not respawn_enabled:
        return
    var tw := create_tween()
    tw.tween_property(model, "rotation:x", -PI / 2.0, 0.35)
    tw.tween_interval(RESPAWN_TIME - 0.35)
    tw.tween_callback(respawn)


func respawn() -> void:
    dead = false
    set_flying(false)
    model.rotation.x = 0.0
    position = spawn_position
    velocity = Vector3.ZERO
    hp = max_hp
    hp_changed.emit(hp, max_hp)
