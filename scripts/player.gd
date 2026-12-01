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
# Админ-фичи: невесомость и множитель скорости полёта
var gravity_zero := false
var fly_speed_mult := 1.0

# Мобильное управление: джойстик (TouchUI) пишет сюда движение,
# свайп камеры - через apply_look(). Клавиатура работает параллельно.
var touch_move := Vector2.ZERO

# Ban-hammer для админа: P - взять/убрать, ЛКМ - ударить (кто попал - забанен).
var hammer_active := false
var hammer_cd := 0.0
var hammer_model: Node3D

# Паркур-навыки (платформа): двойной прыжок, wall-run/jump, подкат, присед,
# урон от падения. Креатор настраивает: max_jumps, hurt от падения автоматич.
var max_jumps := 1
var jumps_used := 0
var wall_slide := false
var wall_normal := Vector3.ZERO
var fall_peak := 0.0
var sliding := false
var slide_t := 0.0
var crouching := false
var slippery := false
var col_shape: CollisionShape3D
var space_prev := false

# Геймпад (Xbox/PlayStation): стики и кнопки читаются напрямую.
var pad_move := Vector2.ZERO
var joy_prev: Dictionary = {}
var pad_fire := false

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
    col_shape = col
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
    _gamepad(delta)

    if flying:
        var up := 0.0
        if not dead and not blocked:
            up = float(_key(KEY_SPACE)) - float(_key(KEY_CTRL))
        velocity.y = move_toward(velocity.y, up * FLY_SPEED * fly_speed_mult, ACCEL * delta)
        fly_time += delta
        model.position.y = sin(fly_time * 2.5) * 0.04  # лёгкое парение
    elif not is_on_floor():
        velocity.y -= GRAVITY * delta * (0.0 if gravity_zero else 1.0)

    # прыжок: край кнопки + двойной прыжок + прыжок от стены
    var space_now: bool = (_key(KEY_SPACE) or _joy_btn(JOY_BUTTON_A)) and not blocked
    var space_edge: bool = space_now and not space_prev
    space_prev = space_now
    if not flying and not dead and not blocked and not sliding:
        if is_on_floor():
            jumps_used = 0
            if space_edge:
                velocity.y = JUMP_VELOCITY * jump_mult
                jumps_used = 1
        elif wall_slide:
            if space_edge:  # прыжок от стены
                velocity = wall_normal * 7.0 + Vector3(0, JUMP_VELOCITY * jump_mult * 0.95, 0)
                jumps_used = max_jumps
        elif space_edge and jumps_used < max_jumps:
            velocity.y = JUMP_VELOCITY * jump_mult * 0.92
            jumps_used += 1

    var input_dir := Vector2.ZERO
    if not dead and not blocked:
        input_dir.x = float(_key(KEY_D) or _key(KEY_RIGHT)) - float(_key(KEY_A) or _key(KEY_LEFT))
        input_dir.y = float(_key(KEY_S) or _key(KEY_DOWN)) - float(_key(KEY_W) or _key(KEY_UP))
        input_dir += touch_move + pad_move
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
    var speed := (FLY_SPEED * fly_speed_mult if flying else SPEED) * speed_mult * (0.45 if crouching else 1.0)
    if sliding:
        # подкат катится по инерции и тормозит
        velocity.x = move_toward(velocity.x, 0.0, 7.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 7.0 * delta)
        slide_t -= delta
        if slide_t <= 0.0 or Vector2(velocity.x, velocity.z).length() < 2.0 or not is_on_floor():
            sliding = false
    else:
        var accel := 14.0 if slippery else ACCEL
        velocity.x = move_toward(velocity.x, dir.x * speed, accel * delta)
        velocity.z = move_toward(velocity.z, dir.z * speed, accel * delta)
    move_and_slide()

    _parkour(delta)
    _animate(delta, dir)
    _update_camera()

    if global_position.y < -40.0:
        die()


func _key(code: Key) -> bool:
    return Input.is_physical_key_pressed(code)


# ---------- паркур-навыки: wall-run, подкат/присед, урон от падения ----------
func _parkour(delta: float) -> void:
    # скольжение/бег по стене: рядом стена, в воздухе, падаем или бежим вперёд
    var was_wall := wall_slide
    wall_slide = false
    if not flying and not is_on_floor() and not dead and not sliding:
        var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
        var up := global_position + Vector3(0, 1.2, 0)
        for side in [1.0, -1.0]:
            var q := PhysicsRayQueryParameters3D.create(up, up + right * side * 0.75)
            q.exclude = [get_rid()]
            var hit := get_world_3d().direct_space_state.intersect_ray(q)
            if hit:
                wall_slide = true
                wall_normal = hit["normal"]
                velocity.y = maxf(velocity.y, -1.8)  # замедленное скольжение
                break
    if wall_slide:
        fall_peak = global_position.y  # стена спасает от урона падения
    elif was_wall and not wall_slide:
        fall_peak = global_position.y

    # подкат (Ctrl в движении) и присед (Ctrl на месте)
    var ctrl_now := _key(KEY_CTRL) and not flying and is_on_floor() and not dead and not Game.is_ui_blocked()
    if ctrl_now and not sliding and not crouching:
        if Vector2(velocity.x, velocity.z).length() > 4.0:
            sliding = true
            slide_t = 0.65
            var d2 := last_move_dir
            velocity.x += d2.x * 10.0
            velocity.z += d2.z * 10.0
        else:
            crouching = true
    if not ctrl_now:
        sliding = false
        crouching = false
    if sliding and not is_on_floor():
        sliding = false
    _set_crouch(crouching or sliding)

    # урон от падения: высшая точка полёта vs точка приземления
    if is_on_floor() or flying or wall_slide:
        if not is_on_floor():
            fall_peak = global_position.y
        else:
            if falling:
                var drop := fall_peak - global_position.y
                if drop > 4.0 and not dead:
                    hurt(minf((drop - 4.0) * 9.0, 100.0))
            falling = false
            fall_peak = global_position.y
    else:
        if not falling:
            falling = true
            fall_peak = global_position.y
        fall_peak = maxf(fall_peak, global_position.y)


var falling := false


## Присед/подкат уменьшают коллизию, чтобы пролезать под препятствиями.
func _set_crouch(on: bool) -> void:
    var cap: CapsuleShape3D = col_shape.shape
    var target := 1.1 if on else 2.0
    if absf(cap.height - target) > 0.05:
        cap.height = target
        col_shape.position.y = target / 2.0


## Проверка стены сбоку для wall-run.
func _wall_ray() -> Dictionary:
    var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
    var up := global_position + Vector3(0, 1.2, 0)
    for side in [1.0, -1.0]:
        var q := PhysicsRayQueryParameters3D.create(up, up + right * side * 0.75)
        q.exclude = [get_rid()]
        var hit := get_world_3d().direct_space_state.intersect_ray(q)
        if hit:
            return hit
    return {}


# ---------- геймпад (Xbox/PlayStation) ----------
func _joy_btn(btn: int) -> bool:
    return Input.get_connected_joypads().size() > 0 and Input.is_joy_button_pressed(0, btn)


## Края кнопок геймпада синтезируют те же события, что клавиатура/тач:
## игры и платформа работают без изменений (изоляция ввода).
func _gamepad(delta: float) -> void:
    if Input.get_connected_joypads().size() == 0:
        pad_move = Vector2.ZERO
        Game.pad_fire = false
        return
    var lx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
    var ly := Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
    pad_move = Vector2(lx, ly) if Vector2(lx, ly).length() > 0.2 else Vector2.ZERO
    var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
    var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
    if Vector2(rx, ry).length() > 0.25:
        yaw -= rx * 2.6 * delta
        pitch = clampf(pitch - ry * 2.0 * delta, -1.3, 0.6)
    Game.pad_fire = Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4

    var edges := [
        [JOY_BUTTON_X, KEY_E], [JOY_BUTTON_B, KEY_V], [JOY_BUTTON_Y, KEY_R],
        [JOY_BUTTON_RIGHT_SHOULDER, KEY_F], [JOY_BUTTON_LEFT_SHOULDER, KEY_SHIFT],
        [JOY_BUTTON_START, KEY_ESCAPE], [JOY_BUTTON_BACK, KEY_ENTER],
        [JOY_BUTTON_DPAD_UP, KEY_1], [JOY_BUTTON_DPAD_LEFT, KEY_2],
        [JOY_BUTTON_DPAD_RIGHT, KEY_3], [JOY_BUTTON_DPAD_DOWN, KEY_4],
        [JOY_BUTTON_LEFT_STICK, KEY_Q], [JOY_BUTTON_RIGHT_STICK, KEY_P],
    ]
    for e in edges:
        var now := _joy_btn(e[0])
        var was: bool = joy_prev.get(e[0], false)
        if now and not was:
            Input.parse_input_event(_ev_key(e[1], true))
            Input.parse_input_event(_ev_key(e[1], false))
        joy_prev[e[0]] = now


func _ev_key(code: Key, pressed: bool) -> InputEventKey:
    var ev := InputEventKey.new()
    ev.physical_keycode = code
    ev.keycode = code
    ev.pressed = pressed
    return ev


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
