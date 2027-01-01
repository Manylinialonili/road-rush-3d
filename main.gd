extends Node3D

const LANES := [-4.0, 0.0, 4.0]
const ROAD_LENGTH := 180.0

var car: CharacterBody3D
var camera: Camera3D
var speed := 0.0
var distance := 0.0
var gas_held := false
var brake_held := false
var game_over := false
var spawn_timer := 1.0
var traffic: Array[Node3D] = []
var score_label: Label
var message_label: Label
var restart_button: Button

func _ready() -> void:
    _build_world()
    _build_car()
    _build_ui()
    _reset_game()

func _material(color: Color, roughness: float = 0.85) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    return m

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    var item := MeshInstance3D.new()
    item.mesh = mesh
    item.position = pos
    item.material_override = _material(color)
    parent.add_child(item)
    return item

func _build_world() -> void:
    # Keep the Android test scene deliberately simple: no fog, sky shader,
    # procedural materials, shadows, or large numbers of decorative meshes.
    var env := WorldEnvironment.new()
    var world := Environment.new()
    world.background_mode = Environment.BG_COLOR
    world.background_color = Color(0.48, 0.68, 0.84)
    world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    world.ambient_light_color = Color(0.72, 0.76, 0.82)
    world.ambient_light_energy = 1.0
    env.environment = world
    add_child(env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -25, 0)
    sun.light_energy = 1.0
    sun.shadow_enabled = false
    add_child(sun)

    _box(self, Vector3(0, -0.75, -82), Vector3(50, 0.5, 220), Color(0.12, 0.38, 0.14))
    _box(self, Vector3(0, -0.36, -82), Vector3(13.5, 0.18, 220), Color(0.075, 0.085, 0.10))
    for side in [-1.0, 1.0]:
        _box(self, Vector3(side * 6.65, -0.22, -82), Vector3(0.16, 0.12, 220), Color(0.92, 0.90, 0.78))
    for z in range(-180, 15, 9):
        for x in [-2.15, 2.15]:
            _box(self, Vector3(x, -0.245, float(z)), Vector3(0.12, 0.07, 4.0), Color(0.95, 0.95, 0.90))

    # Simple roadside trees, kept intentionally low-poly.
    for z in range(-170, 20, 24):
        for x in [-10.0, 10.0]:
            _box(self, Vector3(x, 0.7, float(z)), Vector3(0.42, 1.8, 0.42), Color(0.28, 0.14, 0.07))
            var crown := MeshInstance3D.new()
            var sphere := SphereMesh.new()
            sphere.radius = 1.45
            sphere.height = 2.5
            crown.mesh = sphere
            crown.position = Vector3(x, 2.25, float(z))
            crown.material_override = _material(Color(0.08, 0.32, 0.12))
            add_child(crown)

func _build_car() -> void:
    car = CharacterBody3D.new()
    car.position = Vector3(0, -0.18, 3)
    add_child(car)
    _build_vehicle(car, Color(0.035, 0.28, 0.95))
    camera = Camera3D.new()
    camera.position = Vector3(0, 5.2, 10.5)
    camera.rotation_degrees = Vector3(-19, 0, 0)
    car.add_child(camera)
    camera.current = true

func _build_vehicle(parent: Node3D, paint: Color) -> void:
    _box(parent, Vector3(0, 0.43, 0), Vector3(1.72, 0.62, 3.15), paint)
    _box(parent, Vector3(0, 0.82, -0.18), Vector3(1.32, 0.58, 1.62), paint.darkened(0.16))
    _box(parent, Vector3(0, 0.88, -0.94), Vector3(1.15, 0.38, 0.06), Color(0.025, 0.08, 0.12))
    _box(parent, Vector3(0, 0.88, 0.62), Vector3(1.12, 0.36, 0.06), Color(0.025, 0.08, 0.12))
    for x in [-0.91, 0.91]:
        for z in [-1.0, 1.0]:
            var wheel := MeshInstance3D.new()
            var cylinder := CylinderMesh.new()
            cylinder.top_radius = 0.34
            cylinder.bottom_radius = 0.34
            cylinder.height = 0.22
            cylinder.radial_segments = 12
            wheel.mesh = cylinder
            wheel.position = Vector3(x, 0.28, z)
            wheel.rotation_degrees.z = 90
            wheel.material_override = _material(Color(0.018, 0.02, 0.025))
            parent.add_child(wheel)
    for x in [-0.58, 0.58]:
        _box(parent, Vector3(x, 0.48, -1.60), Vector3(0.30, 0.14, 0.05), Color(1.0, 0.86, 0.52))
        _box(parent, Vector3(x, 0.48, 1.60), Vector3(0.28, 0.13, 0.05), Color(0.8, 0.025, 0.02))

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var panel := Control.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(panel)

    score_label = Label.new()
    score_label.position = Vector2(24, 20)
    score_label.add_theme_font_size_override("font_size", 28)
    score_label.add_theme_color_override("font_color", Color.WHITE)
    panel.add_child(score_label)

    message_label = Label.new()
    message_label.set_anchors_preset(Control.PRESET_CENTER)
    message_label.position = Vector2(-210, -100)
    message_label.size = Vector2(420, 120)
    message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    message_label.add_theme_font_size_override("font_size", 34)
    message_label.add_theme_color_override("font_color", Color.WHITE)
    panel.add_child(message_label)

    var gas := _make_button(panel, "ГАЗ ▲", Vector2(-320, -150), Color(0.05, 0.36, 0.16))
    gas.button_down.connect(func(): gas_held = true)
    gas.button_up.connect(func(): gas_held = false)
    var brake := _make_button(panel, "ТОРМОЗ ▼", Vector2(-160, -150), Color(0.48, 0.08, 0.06))
    brake.button_down.connect(func(): brake_held = true)
    brake.button_up.connect(func(): brake_held = false)

    restart_button = Button.new()
    restart_button.text = "ЗАНОВО"
    restart_button.set_anchors_preset(Control.PRESET_CENTER)
    restart_button.position = Vector2(-100, 25)
    restart_button.size = Vector2(200, 60)
    restart_button.pressed.connect(_reset_game)
    panel.add_child(restart_button)
    restart_button.visible = false

func _make_button(parent: Control, caption: String, offset: Vector2, color: Color) -> Button:
    var b := Button.new()
    b.text = caption
    b.size = Vector2(145, 120)
    b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
    b.position = offset
    b.add_theme_font_size_override("font_size", 24)
    b.add_theme_color_override("font_color", Color.WHITE)
    var style := StyleBoxFlat.new()
    style.bg_color = color
    style.corner_radius_top_left = 18
    style.corner_radius_top_right = 18
    style.corner_radius_bottom_left = 18
    style.corner_radius_bottom_right = 18
    b.add_theme_stylebox_override("normal", style)
    b.add_theme_stylebox_override("hover", style)
    b.add_theme_stylebox_override("pressed", style)
    b.focus_mode = Control.FOCUS_NONE
    parent.add_child(b)
    return b

func _spawn_traffic() -> void:
    var obstacle := Node3D.new()
    obstacle.position = Vector3(LANES[randi() % LANES.size()], -0.18, -115.0)
    add_child(obstacle)
    var colors := [Color(0.9, 0.18, 0.12), Color(0.95, 0.65, 0.08), Color(0.65, 0.2, 0.8)]
    _build_vehicle(obstacle, colors[randi() % colors.size()])
    obstacle.set_meta("traffic_speed", randf_range(20.0, 34.0))
    traffic.append(obstacle)

func _process(delta: float) -> void:
    if game_over:
        return
    if gas_held or Input.is_action_pressed("ui_up"):
        speed = move_toward(speed, 58.0, 24.0 * delta)
    elif brake_held or Input.is_action_pressed("ui_down"):
        speed = move_toward(speed, 0.0 if speed > 0.0 else -18.0, 35.0 * delta)
    else:
        speed = move_toward(speed, 0.0, 3.0 * delta)

    distance += maxf(speed, 0.0) * delta * 0.8
    spawn_timer -= delta
    if spawn_timer <= 0.0 and speed > 2.0:
        _spawn_traffic()
        spawn_timer = 1.45

    for obstacle in traffic.duplicate():
        var other_speed: float = obstacle.get_meta("traffic_speed", 26.0)
        obstacle.position.z += (speed - other_speed) * delta
        if obstacle.position.z > 14.0 or obstacle.position.z < -190.0:
            traffic.erase(obstacle)
            obstacle.queue_free()
            continue
        if absf(obstacle.position.z - car.position.z) < 2.3 and absf(obstacle.position.x - car.position.x) < 1.35:
            _end_game()
            return

    score_label.text = "ДИСТАНЦИЯ  %05d м    СКОРОСТЬ  %d" % [int(distance), int(absf(speed) * 6)]

func _end_game() -> void:
    game_over = true
    message_label.text = "АВАРИЯ!\nДистанция: %d м" % int(distance)
    restart_button.visible = true

func _reset_game() -> void:
    for obstacle in traffic:
        obstacle.queue_free()
    traffic.clear()
    speed = 0.0
    distance = 0.0
    spawn_timer = 1.0
    game_over = false
    gas_held = false
    brake_held = false
    if car:
        car.position = Vector3(0, -0.18, 3)
        car.rotation = Vector3.ZERO
    if message_label:
        message_label.text = ""
    if restart_button:
        restart_button.visible = false
    if score_label:
        score_label.text = "ДИСТАНЦИЯ  00000 м"
