extends Node3D

const ROAD_LENGTH := 180.0
const LANES := [-3.2, 0.0, 3.2]
var car: CharacterBody3D
var camera: Camera3D
var left_held := false
var right_held := false
var gas_held := false
var brake_held := false
var speed := 0.0
var distance := 0.0
var game_over := false
var spawn_timer := 0.0
var traffic: Array[Node3D] = []
var trees: Array[Node3D] = []
var road_markings: Array[MeshInstance3D] = []
var ramps: Array[Node3D] = []
var jump_height := 0.0
var jump_velocity := 0.0
var road_material: ShaderMaterial
var road_scroll_offset := 0.0
var sway_clock := 0.0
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
    e.sky.sky_material = ProceduralSkyMaterial.new()
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.65, 0.72, 0.82)
    e.ambient_light_energy = 0.8
    env.environment = e
    add_child(env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -25, 0)
    sun.light_energy = 1.25
    add_child(sun)

    _box(self, Vector3(0, -0.68, -75), Vector3(42, 0.5, 210), Color(0.12, 0.42, 0.16))
    _box(self, Vector3(0, -0.34, -75), Vector3(10, 0.15, 210), Color(0.12, 0.13, 0.15))
    var asphalt := MeshInstance3D.new()
    var road_mesh := PlaneMesh.new()
    road_mesh.size = Vector2(10.0, 210.0)
    asphalt.mesh = road_mesh
    asphalt.position = Vector3(0, -0.255, -75)
    var road_shader := Shader.new()
    road_shader.code = """
shader_type spatial;
render_mode cull_disabled;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
uniform float road_scroll = 0.0;
void fragment() {
    vec2 uv = UV;
    uv.y += road_scroll;
    // Broad, subtle worn patches plus fine asphalt aggregate.
    float broad = noise(uv * vec2(18.0, 150.0));
    float mid = noise(uv * vec2(150.0, 900.0));
    float fine = hash(floor(uv * vec2(1100.0, 2200.0)));
    float speckle = smoothstep(0.76, 0.98, fine);
    float variation = (broad - 0.5) * 0.075
                    + (mid - 0.5) * 0.055
                    + (fine - 0.5) * 0.065
                    - speckle * 0.018;
    vec3 base = vec3(0.075, 0.083, 0.092);
    ALBEDO = clamp(base + vec3(variation), vec3(0.025), vec3(0.19));
    ROUGHNESS = 0.98;
}
"""
    road_material = ShaderMaterial.new()
    road_material.shader = road_shader
    asphalt.material_override = road_material
    add_child(asphalt)
    for x in [-4.75, 4.75]:
        _box(self, Vector3(x, -0.12, -75), Vector3(0.12, 0.18, 210), Color(0.92, 0.9, 0.78))
        _box(self, Vector3(x * 1.12, -0.10, -75), Vector3(0.65, 0.12, 210), Color(0.32, 0.31, 0.28))
    for x in [-5.0, 5.0]:
        _box(self, Vector3(x, -0.18, -75), Vector3(0.16, 0.12, 210), Color(0.95, 0.9, 0.65))
    for z in range(-175, 10, 10):
        for x in [-1.6, 1.6]:
            var marking := _box(self, Vector3(x, -0.19, z), Vector3(0.12, 0.08, 4.5), Color(0.92, 0.92, 0.88))
            road_markings.append(marking)
    _build_ramps()
    for z in range(-180, 24, 12):
        for x in [-8.0, 8.0]:
            var tree := _create_tree()
            tree.position = Vector3(x, 0, z)
            add_child(tree)
            trees.append(tree)

func _build_ramps() -> void:
    for i in range(3):
        var ramp := Node3D.new()
        ramp.position = Vector3(LANES[randi() % LANES.size()], -0.16, -75.0 - float(i) * 70.0)
        var surface := _box(ramp, Vector3(0, 0.32, 0), Vector3(2.65, 0.22, 5.0), Color(0.95, 0.48, 0.06))
        surface.rotation.x = 0.16
        for side in [-1.0, 1.0]:
            var rail := _box(ramp, Vector3(side * 1.18, 0.48, 0), Vector3(0.16, 0.28, 5.0), Color(0.98, 0.82, 0.12))
            rail.rotation.x = 0.16
        add_child(ramp)
        ramp.set_meta("triggered", false)
        ramps.append(ramp)

func _create_tree() -> Node3D:
    var tree := Node3D.new()
    var trunk := MeshInstance3D.new()
    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.16
    trunk_mesh.bottom_radius = 0.28
    trunk_mesh.height = 2.5
    trunk_mesh.radial_segments = 9
    trunk.mesh = trunk_mesh
    trunk.position.y = 1.15
    var bark := StandardMaterial3D.new()
    bark.albedo_color = Color(0.25, 0.12, 0.055)
    bark.roughness = 1.0
    trunk.material_override = bark
    tree.add_child(trunk)
    var greens := [Color(0.055, 0.27, 0.09), Color(0.075, 0.36, 0.12), Color(0.12, 0.43, 0.15)]
    for i in range(3):
        var crown := MeshInstance3D.new()
        var crown_mesh := SphereMesh.new()
        crown_mesh.radius = 1.15 - float(i) * 0.13
        crown_mesh.height = 2.0 - float(i) * 0.2
        crown.mesh = crown_mesh
        crown.position = Vector3(0, 2.55 + float(i) * 0.62, 0)
        crown.scale = Vector3(1.0 - float(i) * 0.12, 1.0, 0.92 - float(i) * 0.1)
        var leaves := StandardMaterial3D.new()
        leaves.albedo_color = greens[i]
        leaves.roughness = 0.92
        crown.material_override = leaves
        tree.add_child(crown)
    for side in [-1.0, 1.0]:
        var branch := MeshInstance3D.new()
        var branch_mesh := CylinderMesh.new()
        branch_mesh.top_radius = 0.07
        branch_mesh.bottom_radius = 0.12
        branch_mesh.height = 1.15
        branch.mesh = branch_mesh
        branch.position = Vector3(side * 0.42, 2.05, 0)
        branch.rotation_degrees.z = side * 38.0
        branch.material_override = bark
        tree.add_child(branch)
    return tree

func _build_car() -> void:
    car = CharacterBody3D.new()
    car.position = Vector3(0, -0.18, 3)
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
    glass.roughness = 0.16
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
    b.focus_mode = Control.FOCUS_NONE
    b.mouse_filter = Control.MOUSE_FILTER_STOP
    b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
    if is_left:
        b.button_down.connect(func(): left_held = true)
        b.button_up.connect(func(): left_held = false)
    else:
        b.button_down.connect(func(): right_held = true)
        b.button_up.connect(func(): right_held = false)
    parent.add_child(b)

func _make_pedal_button(parent: Control, caption: String, offset: Vector2, is_gas: bool) -> void:
    var b := Button.new()
    b.text = caption
    b.size = Vector2(115, 100)
    b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
    b.position = offset
    b.add_theme_font_size_override("font_size", 22)
    b.focus_mode = Control.FOCUS_NONE
    b.mouse_filter = Control.MOUSE_FILTER_STOP
    b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
    if is_gas:
        b.button_down.connect(func(): gas_held = true)
        b.button_up.connect(func(): gas_held = false)
    else:
        b.button_down.connect(func(): brake_held = true)
        b.button_up.connect(func(): brake_held = false)
    parent.add_child(b)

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
    obstacle.position = Vector3(LANES[randi() % LANES.size()], -0.18, -115.0)
    add_child(obstacle)
    var paint: Color = [Color(0.9, 0.18, 0.12), Color(0.95, 0.65, 0.08), Color(0.65, 0.2, 0.8)][randi() % 3]
    _build_vehicle(obstacle, paint, false)
    obstacle.set_meta("traffic_speed", randf_range(20.0, 34.0))
    traffic.append(obstacle)

func _process(delta: float) -> void:
    if game_over:
        return
    var accelerating := gas_held or Input.is_action_pressed("ui_up")
    var braking := brake_held or Input.is_action_pressed("ui_down")
    if accelerating:
        speed = minf(58.0, speed + 34.0 * delta)
    elif braking:
        speed = maxf(0.0, speed - 52.0 * delta)
    else:
        speed = move_toward(speed, 26.0, 7.0 * delta)
    distance += speed * delta * 0.8
    # A little suspension movement makes the car feel connected to the road.
    if jump_velocity != 0.0 or jump_height > 0.0:
        jump_velocity -= 20.0 * delta
        jump_height = maxf(0.0, jump_height + jump_velocity * delta)
        if jump_height == 0.0:
            jump_velocity = 0.0
    car.position.y = -0.18 + jump_height
    sway_clock += delta
    for tree in trees:
        tree.position.z += speed * delta
        tree.rotation.z = sin(sway_clock * 1.8 + tree.position.z * 0.12) * 0.025
        if tree.position.z > 18.0:
            tree.position.z -= 204.0
    # Scroll the asphalt texture as well as lane dashes to make the road feel like it flows beneath the car.
    road_scroll_offset = fposmod(road_scroll_offset + speed * delta / ROAD_LENGTH, 1.0)
    road_material.set_shader_parameter("road_scroll", road_scroll_offset)
    for marking in road_markings:
        marking.position.z += speed * delta * 0.9
        if marking.position.z > 12.0:
            marking.position.z -= 190.0
    # Ramps approach with the road flow and launch the car when driven over.
    for ramp in ramps:
        ramp.position.z += speed * delta
        if not ramp.get_meta("triggered", false) and absf(ramp.position.z - car.position.z) < 2.6 and absf(ramp.position.x - car.position.x) < 1.55:
            ramp.set_meta("triggered", true)
            if jump_height <= 0.05:
                jump_velocity = 8.5
        if ramp.position.z > 18.0:
            ramp.position.z -= 210.0
            ramp.position.x = LANES[randi() % LANES.size()]
            ramp.set_meta("triggered", false)
    spawn_timer -= delta
    if spawn_timer <= 0:
        _spawn_traffic()
        spawn_timer = maxf(0.72, 1.5 - distance / 1800.0)
    var steer := 0.0
    if left_held or Input.is_action_pressed("ui_left"):
        steer -= 1.0
    if right_held or Input.is_action_pressed("ui_right"):
        steer += 1.0
    car.position.x = clampf(car.position.x + steer * 10.0 * delta, -4.1, 4.1)
    for obstacle in traffic.duplicate():
        # Traffic travels forward independently in world space; relative motion depends on player speed.
        var traffic_speed: float = obstacle.get_meta("traffic_speed", 26.0)
        obstacle.position.z += (speed - traffic_speed) * delta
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
    left_held = false
    right_held = false
    gas_held = false
    brake_held = false
    sway_clock = 0.0
    jump_height = 0.0
    jump_velocity = 0.0
    car.position = Vector3(0, -0.18, 3)
    message_label.text = ""
    var restart: Button = message_label.get_meta("restart_button")
    restart.visible = false
    score_label.text = "ДИСТАНЦИЯ  00000 м"
