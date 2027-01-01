extends Node3D

var car: Node3D
var camera: Camera3D
var status_label: Label
var speed := 0.0
var distance := 0.0
var gas := false
var left := false
var right := false

func _ready() -> void:
    # Minimal Android-safe scene: built-in meshes and StandardMaterial3D only.
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.42, 0.68, 0.88)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.8, 0.82, 0.86)
    env.ambient_light_energy = 1.0
    world.environment = env
    add_child(world)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-55, -25, 0)
    sun.light_energy = 1.2
    add_child(sun)

    _make_box(Vector3(0, -0.65, -65), Vector3(40, 0.5, 160), Color(0.12, 0.42, 0.16))
    _make_box(Vector3(0, -0.32, -65), Vector3(13, 0.16, 160), Color(0.12, 0.13, 0.15))
    for z in range(-140, 10, 10):
        _make_box(Vector3(-2.15, -0.20, z), Vector3(0.12, 0.06, 4.5), Color.WHITE)
        _make_box(Vector3(2.15, -0.20, z), Vector3(0.12, 0.06, 4.5), Color.WHITE)

    car = Node3D.new()
    car.position = Vector3(0, 0, 3)
    add_child(car)
    _make_box(Vector3(0, 0.45, 0), Vector3(1.8, 0.65, 3.2), Color(0.03, 0.25, 0.95), car)
    _make_box(Vector3(0, 0.92, -0.15), Vector3(1.3, 0.5, 1.5), Color(0.03, 0.08, 0.12), car)

    camera = Camera3D.new()
    camera.position = Vector3(0, 5.2, 10.5)
    camera.rotation_degrees.x = -19
    camera.current = true
    car.add_child(camera)

    var ui := CanvasLayer.new()
    add_child(ui)
    status_label = Label.new()
    status_label.position = Vector2(24, 20)
    status_label.add_theme_font_size_override("font_size", 30)
    status_label.add_theme_color_override("font_color", Color.WHITE)
    status_label.text = "ROAD RUSH 3D — TEST"
    ui.add_child(status_label)

    var gas_button := Button.new()
    gas_button.text = "ГАЗ"
    gas_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
    gas_button.position = Vector2(-190, -150)
    gas_button.size = Vector2(150, 110)
    ui.add_child(gas_button)
    gas_button.button_down.connect(func(): gas = true)
    gas_button.button_up.connect(func(): gas = false)

    var left_button := Button.new()
    left_button.text = "◀"
    left_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    left_button.position = Vector2(20, -150)
    left_button.size = Vector2(110, 110)
    ui.add_child(left_button)
    left_button.button_down.connect(func(): left = true)
    left_button.button_up.connect(func(): left = false)

    var right_button := Button.new()
    right_button.text = "▶"
    right_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    right_button.position = Vector2(145, -150)
    right_button.size = Vector2(110, 110)
    ui.add_child(right_button)
    right_button.button_down.connect(func(): right = true)
    right_button.button_up.connect(func(): right = false)

func _make_box(pos: Vector3, size: Vector3, color: Color, parent: Node3D = null) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    var item := MeshInstance3D.new()
    item.mesh = mesh
    item.position = pos
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.9
    item.material_override = mat
    if parent == null:
        add_child(item)
    else:
        parent.add_child(item)

func _process(delta: float) -> void:
    if gas:
        speed = move_toward(speed, 35.0, 18.0 * delta)
    else:
        speed = move_toward(speed, 0.0, 5.0 * delta)
    var steer := float(right) - float(left)
    car.position.x = clampf(car.position.x + steer * delta * (2.0 + speed * 0.08), -5.0, 5.0)
    distance += speed * delta * 0.5
    status_label.text = "ROAD RUSH 3D  |  %03d km/h  |  %04d m" % [int(speed * 6.0), int(distance)]
