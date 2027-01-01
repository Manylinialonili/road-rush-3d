extends Node3D

const ROAD_LENGTH := 180.0
const LANES := [-4.2, 0.0, 4.2]
var car: CharacterBody3D
var camera: Camera3D
var left_held := false
var right_held := false
var gas_held := false
var brake_held := false
var active_touches: Dictionary = {}
var touch_buttons: Dictionary = {}
var speed := 0.0
var distance := 0.0
var game_over := false
var spawn_timer := 0.0
var traffic: Array[Node3D] = []
var moving_scenery: Array[Node3D] = []
var score_label: Label
var message_label: Label

func _ready() -> void:
    _build_world()
    _build_car()
    _build_ui()
    _reset_game()

func _build_world() -> void:
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_SKY
    e.sky = Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color(0.12, 0.28, 0.52)
    sky_mat.sky_horizon_color = Color(0.68, 0.78, 0.9)
    sky_mat.ground_bottom_color = Color(0.12, 0.14, 0.16)
    sky_mat.ground_horizon_color = Color(0.48, 0.53, 0.57)
    sky_mat.sun_angle_max = 18.0
    sky_mat.sun_curve = 0.18
    e.sky.sky_material = sky_mat
    e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    e.ambient_light_energy = 0.72
    e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    e.tonemap_exposure = 1.05
    e.tonemap_white = 5.0
    e.glow_enabled = true
    e.glow_intensity = 0.35
    e.glow_strength = 0.8
    e.ssao_enabled = true
    e.ssao_radius = 1.2
    e.ssao_intensity = 1.1
    e.fog_enabled = true
    e.fog_light_color = Color(0.68, 0.76, 0.86)
    e.fog_density = 0.0018
    env.environment = e
    add_child(env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-38, -28, 0)
    sun.light_color = Color(1.0, 0.91, 0.78)
    sun.light_energy = 1.45
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 90.0
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
    sun.directional_shadow_split_1 = 0.12
    sun.directional_shadow_split_2 = 0.32
    sun.directional_shadow_split_3 = 0.62
    add_child(sun)

    _box(self, Vector3(0, -0.68, -82), Vector3(70, 0.5, 230), Color(0.12, 0.42, 0.16))
    var asphalt_mat := StandardMaterial3D.new()
    asphalt_mat.albedo_color = Color(0.105, 0.115, 0.13)
    asphalt_mat.roughness = 0.96
    asphalt_mat.metallic = 0.04
    for z in range(-190, 25, 5):
        var center := road_curve(float(z))
        var slope := (road_curve(float(z) + 1.0) - road_curve(float(z) - 1.0)) * 0.5
        var segment := _box(self, Vector3(center, -0.34, z), Vector3(14.0, 0.15, 5.2), Color(0.105, 0.115, 0.13))
        segment.material_override = asphalt_mat
        segment.rotation.y = -atan(slope)
        for side in [-1.0, 1.0]:
            var edge := _box(self, Vector3(center + side * 6.72, -0.19, z), Vector3(0.18, 0.12, 5.2), Color(0.96, 0.9, 0.68))
            edge.rotation.y = -atan(slope)
    for z in range(-185, 20, 10):
        var center := road_curve(float(z))
        var slope := (road_curve(float(z) + 1.0) - road_curve(float(z) - 1.0)) * 0.5
        for lane_x in [-2.1, 2.1]:
            var dash := _box(self, Vector3(center + lane_x, -0.19, z), Vector3(0.14, 0.07, 4.2), Color(0.94, 0.94, 0.88))
            dash.rotation.y = -atan(slope)
            dash.set_meta("road_lateral", lane_x)
            moving_scenery.append(dash)
    for z in range(-190, 25, 13):
        var center := road_curve(float(z))
        for side in [-1.0, 1.0]:
            var lateral := side * 10.5
            var tree := Node3D.new()
            tree.position = Vector3(center + lateral, 0, z)
            tree.set_meta("road_lateral", lateral)
            add_child(tree)
            _box(tree, Vector3(0, 1.0, 0), Vector3(0.5, 2.0, 0.5), Color(0.32, 0.19, 0.1))
            _box(tree, Vector3(0, 2.7, 0), Vector3(2.0, 2.2, 2.0), Color(0.08, 0.38, 0.16))
            moving_scenery.append(tree)

func road_curve(z: float) -> float:
    return sin((z + 20.0) * 0.012) * 5.2 + sin((z - 48.0) * 0.006) * 2.0

func _build_car() -> void:
    car = CharacterBody3D.new()
    car.position = Vector3(road_curve(3.0), 0.35, 3)
    add_child(car)
    _build_vehicle(car, Color(0.035, 0.28, 0.95), true)
    camera = Camera3D.new()
    camera.position = Vector3(0, 5.2, 10.5)
    camera.rotation_degrees = Vector3(-19, 0, 0)
    camera.current = true
    car.add_child(camera)

func _build_vehicle(parent: Node3D, paint: Color, is_player: bool) -> void:
    var body := _box(parent, Vector3(0, 0.43, 0), Vector3(1.72, 0.62, 3.15), paint)
    var body_mat := StandardMaterial3D.new()
    body_mat.albedo_color = paint
    body_mat.metallic = 0.48
    body_mat.roughness = 0.28
    body.material_override = body_mat
    _box(parent, Vector3(0, 0.82, -0.18), Vector3(1.32, 0.58, 1.62), paint.darkened(0.12))
    var glass := StandardMaterial3D.new()
    glass.albedo_color = Color(0.035, 0.12, 0.19)
    glass.metallic = 0.25
    glass.roughness = 0.1
    var windshield := _box(parent, Vector3(0, 0.88, -0.94), Vector3(1.16, 0.39, 0.055), Color.WHITE)
    windshield.material_override = glass
    var rear_glass := _box(parent, Vector3(0, 0.88, 0.62), Vector3(1.12, 0.36, 0.055), Color.WHITE)
    rear_glass.material_override = glass
    for x in [-0.69, 0.69]:
        var side_window := _box(parent, Vector3(x, 0.88, -0.15), Vector3(0.035, 0.36, 0.92), Color.WHITE)
        side_window.material_override = glass
    for x in [-0.58, 0.58]:
        var headlight_mat := StandardMaterial3D.new()
        headlight_mat.albedo_color = Color(1.0, 0.91, 0.65)
        headlight_mat.emission_enabled = true
        headlight_mat.emission = Color(1.0, 0.78, 0.42)
        var lamp := _box(parent, Vector3(x, 0.48, -1.59), Vector3(0.34, 0.16, 0.045), Color.WHITE)
        lamp.material_override = headlight_mat
        _box(parent, Vector3(x, 0.48, 1.59), Vector3(0.3, 0.14, 0.045), Color(0.8, 0.025, 0.02))
    _box(parent, Vector3(0, 0.17, -1.61), Vector3(1.55, 0.16, 0.12), Color(0.12, 0.13, 0.15))
    _box(parent, Vector3(0, 0.17, 1.61), Vector3(1.55, 0.16, 0.12), Color(0.12, 0.13, 0.15))
    for x in [-0.91, 0.91]:
        for z in [-1.0, 1.0]:
            var wheel := MeshInstance3D.new()
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.34
            wheel_mesh.bottom_radius = 0.34
            wheel_mesh.height = 0.22
            wheel_mesh.radial_segments = 16
            wheel.mesh = wheel_mesh
            wheel.position = Vector3(x, 0.28, z)
            wheel.rotation_degrees.z = 90
            var rubber := StandardMaterial3D.new()
            rubber.albedo_color = Color(0.018, 0.02, 0.025)
            rubber.roughness = 0.98
            wheel.material_override = rubber
            parent.add_child(wheel)
            var hub := MeshInstance3D.new()
            var hub_mesh := CylinderMesh.new()
            hub_mesh.top_radius = 0.16
            hub_mesh.bottom_radius = 0.16
            hub_mesh.height = 0.235
            hub_mesh.radial_segments = 12
            hub.mesh = hub_mesh
            hub.position = Vector3(x * 1.012, 0.28, z)
            hub.rotation_degrees.z = 90
            var metal := StandardMaterial3D.new()
            metal.albedo_color = Color(0.52, 0.56, 0.62)
            metal.metallic = 0.8
            hub.material_override = metal
            parent.add_child(hub)
    if is_player:
        _box(parent, Vector3(0, 0.16, 0.05), Vector3(1.45, 0.08, 1.25), Color(0.025, 0.03, 0.04))

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var panel := Control.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(panel)

    score_label = Label.new()
    score_label.position = Vector2(28, 22)
    score_label.add_theme_font_size_override("font_size", 32)
    score_label.add_theme_color_override("font_color", Color.WHITE)
    panel.add_child(score_label)

    message_label = Label.new()
    message_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    message_label.position = Vector2(-220, -85)
    message_label.size = Vector2(440, 170)
    message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    message_label.add_theme_font_size_override("font_size", 38)
    message_label.add_theme_color_override("font_color", Color.WHITE)
    panel.add_child(message_label)

    _make_hold_button(panel, "◀", Vector2(35, -145), true)
    _make_hold_button(panel, "▶", Vector2(175, -145), false)
    _make_pedal_button(panel, "ГАЗ ▲", Vector2(-260, -145), true)
    _make_pedal_button(panel, "ТОРМОЗ ▼", Vector2(-130, -145), false)
    var restart := Button.new()
    restart.text = "ЗАНОВО"
    restart.position = Vector2(-105, 25)
    restart.size = Vector2(210, 62)
    restart.set_anchors_preset(Control.PRESET_CENTER)
    restart.add_theme_font_size_override("font_size", 24)
    restart.pressed.connect(_reset_game)
    panel.add_child(restart)
    restart.visible = false
    message_label.set_meta("restart_button", restart)

func _make_hold_button(parent: Control, caption: String, offset: Vector2, is_left: bool) -> void:
    var b := Button.new()
    b.text = caption
    b.size = Vector2(115, 100)
    b.position = Vector2(offset.x, 0)
    b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
    b.position = offset
    b.add_theme_font_size_override("font_size", 42)
    parent.add_child(b)
    touch_buttons["left" if is_left else "right"] = b

func _make_pedal_button(parent: Control, caption: String, offset: Vector2, is_gas: bool) -> void:
    var b := Button.new()
    b.text = caption
    b.size = Vector2(115, 100)
    b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
    b.position = offset
    b.add_theme_font_size_override("font_size", 22)
    parent.add_child(b)
    touch_buttons["gas" if is_gas else "brake"] = b

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.position = pos
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.85
    mi.material_override = mat
    parent.add_child(mi)
    return mi

func _spawn_traffic() -> void:
    var obstacle := Node3D.new()
    obstacle.position = Vector3(road_curve(-115.0) + LANES[randi() % LANES.size()], 0.0, -115.0)
    add_child(obstacle)
    var paint: Color = [Color(0.9, 0.18, 0.12), Color(0.95, 0.65, 0.08), Color(0.65, 0.2, 0.8)][randi() % 3]
    _build_vehicle(obstacle, paint, false)
    # Each traffic car gets its own cruising speed, independent of the player's throttle.
    obstacle.set_meta("traffic_speed", randf_range(12.0, 38.0))
    traffic.append(obstacle)

func _input(event: InputEvent) -> void:
    # Track each finger independently so several touch buttons can be held together.
    if event is InputEventScreenTouch:
        if event.pressed:
            var point: Vector2 = event.position
            for action in touch_buttons:
                var button: Button = touch_buttons[action]
                if button.visible and button.get_global_rect().has_point(point):
                    active_touches[event.index] = action
                    _refresh_touch_controls()
                    break
        else:
            active_touches.erase(event.index)
            _refresh_touch_controls()

func _refresh_touch_controls() -> void:
    left_held = active_touches.values().has("left")
    right_held = active_touches.values().has("right")
    gas_held = active_touches.values().has("gas")
    brake_held = active_touches.values().has("brake")

func _process(delta: float) -> void:
    if game_over:
        return
    if gas_held or Input.is_action_pressed("ui_up"):
        speed = minf(58.0, speed + 34.0 * delta)
    elif brake_held or Input.is_action_pressed("ui_down"):
        speed = maxf(0.0, speed - 52.0 * delta)
    else:
        speed = move_toward(speed, 0.0, 18.0 * delta)
    distance += speed * delta * 0.8

    # Move road markings and roadside scenery with the player's forward motion.
    for scenery in moving_scenery:
        scenery.position.z += speed * delta
        if scenery.position.z > 18.0:
            scenery.position.z -= 205.0
        var lateral := float(scenery.get_meta("road_lateral", 0.0))
        scenery.position.x = road_curve(scenery.position.z) + lateral

    spawn_timer -= delta
    if spawn_timer <= 0:
        _spawn_traffic()
        spawn_timer = maxf(0.72, 1.5 - distance / 1800.0)
    var steer := 0.0
    if left_held or Input.is_action_pressed("ui_left"):
        steer -= 1.0
    if right_held or Input.is_action_pressed("ui_right"):
        steer += 1.0
    car.position.x = clampf(car.position.x + steer * 11.0 * delta, road_curve(car.position.z) - 5.5, road_curve(car.position.z) + 5.5)
    for obstacle in traffic.duplicate():
        var traffic_speed: float = float(obstacle.get_meta("traffic_speed", 24.0))
        # Relative movement: player's speed and this traffic car's own speed are separate.
        obstacle.position.z += (speed - traffic_speed) * delta
        var lane_index := clampi(int(round((obstacle.position.x - road_curve(obstacle.position.z)) / 4.2)) + 1, 0, 2)
        obstacle.position.x = road_curve(obstacle.position.z) + LANES[lane_index]
        if obstacle.position.z > 13:
            traffic.erase(obstacle)
            obstacle.queue_free()
            continue
        if absf(obstacle.position.z - car.position.z) < 2.2 and absf(obstacle.position.x - car.position.x) < 1.35:
            _end_game()
            return
    score_label.text = "ДИСТАНЦИЯ  %05d м    СКОРОСТЬ  %d" % [int(distance), int(speed * 6)]

func _end_game() -> void:
    game_over = true
    message_label.text = "АВАРИЯ!\nДистанция: %d м" % int(distance)
    var restart: Button = message_label.get_meta("restart_button")
    restart.visible = true

func _reset_game() -> void:
    for obstacle in traffic:
        obstacle.queue_free()
    traffic.clear()
    distance = 0.0
    speed = 0.0
    spawn_timer = 0.8
    game_over = false
    active_touches.clear()
    left_held = false
    right_held = false
    gas_held = false
    brake_held = false
    car.position = Vector3(0, 0.35, 3)
    message_label.text = ""
    var restart: Button = message_label.get_meta("restart_button")
    restart.visible = false
    score_label.text = "ДИСТАНЦИЯ  00000 м"
