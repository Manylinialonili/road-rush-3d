extends Node3D

const ROAD_LENGTH := 180.0
const LANES := [-4.25, 0.0, 4.25]
const CURVE_AMPLITUDE := 3.2
func road_curve(z: float) -> float:
    return sin((z + 18.0) * 0.012) * CURVE_AMPLITUDE + sin((z - 52.0) * 0.006) * 1.15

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
var road_material: ShaderMaterial
var grass_material: ShaderMaterial
var road_scroll_offset := 0.0
var sway_clock := 0.0
var active_touches: Dictionary = {}
var touch_buttons: Dictionary = {}
var steering_angle := 0.0
var steering_input := 0.0
var lateral_velocity := 0.0
var wheel_center := Vector2.ZERO
var wheel_knob: Button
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
    e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    e.ssao_enabled = true
    e.ssao_radius = 2.0
    e.ssao_intensity = 1.4
    e.ssil_enabled = true
    e.ssil_intensity = 0.45
    e.fog_enabled = true
    e.fog_light_color = Color(0.66, 0.75, 0.84)
    e.fog_density = 0.0018
    env.environment = e
    add_child(env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -25, 0)
    sun.light_energy = 1.35
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 90.0
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    add_child(sun)

    _box(self, Vector3(0, -0.68, -75), Vector3(50, 0.5, 210), Color(0.12, 0.42, 0.16))
    # Procedural grass with several scales of color and blade-like variation.
    var grass := MeshInstance3D.new()
    var grass_mesh := PlaneMesh.new()
    grass_mesh.size = Vector2(50.0, 210.0)
    grass.mesh = grass_mesh
    grass.position = Vector3(0, -0.414, -75)
    var grass_shader := Shader.new()
    grass_shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform float grass_scroll = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1.0,0.0)),f.x),mix(hash(i+vec2(0.0,1.0)),hash(i+vec2(1.0,1.0)),f.x),f.y);
}
void fragment() {
    vec2 uv = UV + vec2(0.0, grass_scroll);
    vec2 p=uv*vec2(34.0,180.0);
    float broad=noise(p*0.22);
    float patches=noise(p*1.7);
    float blades=hash(floor(p*vec2(95.0,260.0)));
    vec3 dark=vec3(0.025,0.105,0.035);
    vec3 light=vec3(0.13,0.29,0.065);
    ALBEDO=mix(dark,light,broad*0.48+patches*0.35+blades*0.17);
    ROUGHNESS=1.0;
}
"""
    var grass_mat := ShaderMaterial.new()
    grass_mat.shader = grass_shader
    grass_material = grass_mat
    grass.material_override = grass_mat
    add_child(grass)
    _box(self, Vector3(0, -0.34, -75), Vector3(13.5, 0.15, 210), Color(0.12, 0.13, 0.15))
    for side in [-1.0, 1.0]:
        _box(self, Vector3(side * 7.05, -0.37, -75), Vector3(0.7, 0.12, 210), Color(0.24, 0.22, 0.17))
        _box(self, Vector3(side * 7.65, -0.36, -75), Vector3(0.08, 0.10, 210), Color(0.48, 0.43, 0.31))
    var asphalt := MeshInstance3D.new()
    var road_mesh := PlaneMesh.new()
    road_mesh.size = Vector2(13.5, 210.0)
    road_mesh.subdivide_depth = 180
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
void vertex() {
    float z = VERTEX.z - 75.0;
    VERTEX.x += sin((z + 18.0) * 0.012) * 3.2 + sin((z - 52.0) * 0.006) * 1.15;
}
void fragment() {
    vec2 uv = UV;
    uv.y += road_scroll;
    vec2 p = uv * vec2(1.0, 8.0);
    float large_grain = noise(p * vec2(9.0, 15.0));
    float patch_noise = noise(p * vec2(3.2, 5.5));
    float aggregate = noise(p * vec2(150.0, 330.0));
    float micro = hash(floor(p * vec2(950.0, 1800.0)));
    float pits = smoothstep(0.72, 0.96, micro);
    float tire_left = exp(-pow((uv.x - 0.34) * 34.0, 2.0));
    float tire_right = exp(-pow((uv.x - 0.66) * 34.0, 2.0));
    float tire_wear = (tire_left + tire_right) * 0.018;
    float seam = smoothstep(0.985, 0.998, noise(p * vec2(1.7, 28.0)));
    float fine_grit = noise(p * vec2(430.0, 920.0));
    float pebble = noise(p * vec2(78.0, 165.0));
    float crack_noise = noise(p * vec2(8.0, 42.0));
    float crack = smoothstep(0.80, 0.88, crack_noise) * (1.0 - smoothstep(0.88, 0.96, crack_noise));
    float variation = (large_grain - 0.5) * 0.07
                    + (patch_noise - 0.5) * 0.09
                    + (aggregate - 0.5) * 0.12
                    + (fine_grit - 0.5) * 0.045
                    + (pebble - 0.5) * 0.035
                    - pits * 0.045 - tire_wear - seam * 0.035 - crack * 0.025;
    vec3 asphalt_dark = vec3(0.028, 0.033, 0.039);
    vec3 asphalt_light = vec3(0.105, 0.111, 0.116);
    vec3 base = mix(asphalt_dark, asphalt_light, patch_noise * 0.58 + 0.16);
    ALBEDO = clamp(base + vec3(variation), vec3(0.012), vec3(0.22));
    float height_detail = aggregate * 0.55 + fine_grit * 0.3 + pits * 0.15;
    NORMAL = normalize(vec3(-dFdx(height_detail) * 0.32, -dFdy(height_detail) * 0.32, 1.0));
    ROUGHNESS = 0.97 - aggregate * 0.12;
    METALLIC = 0.0;
}
"""
    road_material = ShaderMaterial.new()
    road_material.shader = road_shader
    asphalt.material_override = road_material
    add_child(asphalt)
    for z in range(-180, 15, 5):
        var bend := road_curve(float(z))
        for side in [-1.0, 1.0]:
            var edge := _box(self, Vector3(bend + side * 6.55, -0.12, z), Vector3(0.12, 0.18, 5.2), Color(0.92, 0.9, 0.78))
            edge.rotation.y = -atan((road_curve(float(z + 2)) - road_curve(float(z - 2))) / 4.0)
            var shoulder := _box(self, Vector3(bend + side * 7.05, -0.10, z), Vector3(0.65, 0.12, 5.2), Color(0.32, 0.31, 0.28))
            shoulder.rotation.y = edge.rotation.y
    for z in range(-175, 10, 10):
        for x in [-2.15, 2.15]:
            var marking := _box(self, Vector3(road_curve(float(z)) + x, -0.19, z), Vector3(0.12, 0.08, 4.5), Color(0.92, 0.92, 0.88))
            road_markings.append(marking)
    for z in range(-180, 24, 12):
        for x in [-9.8, 9.8]:
            var tree := _create_tree()
            tree.position = Vector3(road_curve(float(z)) + x, 0, z)
            add_child(tree)
            trees.append(tree)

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
    trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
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
        leaves.vertex_color_use_as_albedo = false
        crown.material_override = leaves
        crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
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
    var body_shader := Shader.new()
    body_shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 paint_color : source_color = vec4(0.035, 0.28, 0.95, 1.0);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
    vec2 p = UV * vec2(420.0, 720.0);
    float flake = smoothstep(0.72, 0.98, hash(floor(p)));
    float broad = sin(UV.y * 18.0) * 0.012;
    ALBEDO = paint_color.rgb * (0.94 + broad + flake * 0.10);
    METALLIC = 0.72;
    ROUGHNESS = 0.22 + flake * 0.08;
    SPECULAR = 0.72;
    CLEARCOAT = 1.0;
    CLEARCOAT_ROUGHNESS = 0.12;
}
"""
    var body_mat := ShaderMaterial.new()
    body_mat.shader = body_shader
    body_mat.set_shader_parameter("paint_color", Color(paint.r, paint.g, paint.b, 1.0))
    body.material_override = body_mat
    _box(parent, Vector3(0, 0.82, -0.18), Vector3(1.32, 0.58, 1.62), paint.darkened(0.12))
    var glass := StandardMaterial3D.new()
    glass.albedo_color = Color(0.018, 0.075, 0.105)
    glass.metallic = 0.42
    glass.roughness = 0.12
    glass.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
    glass.clearcoat_enabled = true
    glass.clearcoat = 0.9
    glass.clearcoat_roughness = 0.08
    var windshield := _box(parent, Vector3(0, 0.88, -0.94), Vector3(1.16, 0.39, 0.055), Color.WHITE)
    windshield.material_override = glass
    var rear_glass := _box(parent, Vector3(0, 0.88, 0.62), Vector3(1.12, 0.36, 0.055), Color.WHITE)
    rear_glass.material_override = glass
    for x in [-0.69, 0.69]:
        var side_window := _box(parent, Vector3(x, 0.88, -0.15), Vector3(0.035, 0.36, 0.92), Color.WHITE)
        side_window.material_override = glass
    # Fine body accents, door seams and lower front intake.
    for side in [-1.0, 1.0]:
        var door_seam := _box(parent, Vector3(side * 0.866, 0.47, 0.12), Vector3(0.012, 0.36, 0.012), Color(0.012, 0.018, 0.025))
        var handle := _box(parent, Vector3(side * 0.878, 0.68, 0.34), Vector3(0.025, 0.035, 0.18), Color(0.48, 0.52, 0.58))
    _box(parent, Vector3(0, 0.35, -1.635), Vector3(0.78, 0.12, 0.035), Color(0.012, 0.016, 0.021))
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
            var rim_ring := MeshInstance3D.new()
            var ring_mesh := TorusMesh.new()
            ring_mesh.inner_radius = 0.105
            ring_mesh.outer_radius = 0.145
            rim_ring.mesh = ring_mesh
            rim_ring.position = Vector3(x * 1.02, 0.28, z)
            rim_ring.rotation_degrees.y = 90
            var rim_mat := StandardMaterial3D.new()
            rim_mat.albedo_color = Color(0.72, 0.76, 0.82)
            rim_mat.metallic = 0.92
            rim_mat.roughness = 0.2
            rim_ring.material_override = rim_mat
            parent.add_child(rim_ring)
    _box(parent, Vector3(0, 0.17, -0.42), Vector3(1.66, 0.12, 2.35), paint.darkened(0.18))
    # Sculpted hood highlights, side skirts, mirrors and rear aero details.
    var hood_mat := StandardMaterial3D.new()
    hood_mat.albedo_color = paint.lightened(0.12)
    hood_mat.metallic = 0.55
    hood_mat.roughness = 0.24
    var hood_line := _box(parent, Vector3(0, 0.755, -1.02), Vector3(0.055, 0.018, 0.82), paint.lightened(0.18))
    hood_line.material_override = hood_mat
    for side in [-1.0, 1.0]:
        var skirt := _box(parent, Vector3(side * 0.84, 0.22, 0.0), Vector3(0.12, 0.16, 2.45), Color(0.025, 0.03, 0.04))
        var mirror := _box(parent, Vector3(side * 0.91, 0.82, -0.48), Vector3(0.28, 0.16, 0.3), paint.darkened(0.12))
        mirror.rotation.z = side * -0.12
        var arch_front := _box(parent, Vector3(side * 0.87, 0.36, -1.0), Vector3(0.12, 0.12, 0.82), Color(0.018, 0.02, 0.025))
        var arch_rear := _box(parent, Vector3(side * 0.87, 0.36, 1.0), Vector3(0.12, 0.12, 0.82), Color(0.018, 0.02, 0.025))
    var spoiler := _box(parent, Vector3(0, 1.05, 1.38), Vector3(1.55, 0.09, 0.24), Color(0.025, 0.03, 0.04))
    for side in [-1.0, 1.0]:
        _box(parent, Vector3(side * 0.48, 0.96, 1.34), Vector3(0.08, 0.22, 0.12), Color(0.035, 0.04, 0.05))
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
    _make_steering_wheel(panel)
    _make_pedal_button(panel, "ГАЗ ▲", Vector2(-306, -154), true)
    _make_pedal_button(panel, "НАЗАД ▼", Vector2(-156, -154), false)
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

func _make_steering_wheel(parent: Control) -> void:
    var wheel := Button.new()
    wheel.text = ""
    wheel.size = Vector2(184, 184)
    wheel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    wheel.position = Vector2(20, -204)
    wheel_center = wheel.size * 0.5
    _style_touch_button(wheel, Color(0.045, 0.065, 0.09, 0.94), Color(0.045, 0.065, 0.09, 0.94), 24)
    var rim := StyleBoxFlat.new()
    rim.bg_color = Color(0.045, 0.065, 0.09, 0.94)
    rim.corner_radius_top_left = 92
    rim.corner_radius_top_right = 92
    rim.corner_radius_bottom_left = 92
    rim.corner_radius_bottom_right = 92
    rim.border_width_left = 7
    rim.border_width_right = 7
    rim.border_width_top = 7
    rim.border_width_bottom = 7
    rim.border_color = Color(0.36, 0.48, 0.60)
    wheel.add_theme_stylebox_override("normal", rim)
    wheel.add_theme_stylebox_override("hover", rim)
    wheel.add_theme_stylebox_override("pressed", rim)
    wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(wheel)
    var hub := Panel.new()
    hub.size = Vector2(62, 62)
    hub.position = wheel_center - hub.size * 0.5
    var hub_style := StyleBoxFlat.new()
    hub_style.bg_color = Color(0.16, 0.22, 0.30, 1.0)
    hub_style.corner_radius_top_left = 31
    hub_style.corner_radius_top_right = 31
    hub_style.corner_radius_bottom_left = 31
    hub_style.corner_radius_bottom_right = 31
    hub_style.border_width_left = 3
    hub_style.border_width_right = 3
    hub_style.border_width_top = 3
    hub_style.border_width_bottom = 3
    hub_style.border_color = Color(0.62, 0.72, 0.82)
    hub.add_theme_stylebox_override("panel", hub_style)
    hub.mouse_filter = Control.MOUSE_FILTER_IGNORE
    wheel.add_child(hub)
    wheel_knob = Button.new()
    wheel_knob.text = ""
    wheel_knob.size = Vector2(34, 34)
    wheel_knob.position = wheel_center - wheel_knob.size * 0.5
    var knob_style := StyleBoxFlat.new()
    knob_style.bg_color = Color(0.75, 0.82, 0.90)
    knob_style.corner_radius_top_left = 17
    knob_style.corner_radius_top_right = 17
    knob_style.corner_radius_bottom_left = 17
    knob_style.corner_radius_bottom_right = 17
    knob_style.border_width_left = 2
    knob_style.border_width_right = 2
    knob_style.border_width_top = 2
    knob_style.border_width_bottom = 2
    knob_style.border_color = Color(0.18, 0.25, 0.34)
    wheel_knob.add_theme_stylebox_override("normal", knob_style)
    wheel_knob.add_theme_stylebox_override("hover", knob_style)
    wheel_knob.add_theme_stylebox_override("pressed", knob_style)
    wheel_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
    wheel.add_child(wheel_knob)
    touch_buttons["wheel"] = wheel

func _style_touch_button(b: Button, base: Color, pressed: Color, font_size: int) -> void:
    b.add_theme_font_size_override("font_size", font_size)
    b.add_theme_color_override("font_color", Color(1, 1, 1))
    b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
    b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
    b.add_theme_constant_override("outline_size", 0)
    var normal := StyleBoxFlat.new()
    normal.bg_color = base
    normal.corner_radius_top_left = 22
    normal.corner_radius_top_right = 22
    normal.corner_radius_bottom_left = 22
    normal.corner_radius_bottom_right = 22
    normal.border_width_left = 2
    normal.border_width_right = 2
    normal.border_width_top = 2
    normal.border_width_bottom = 5
    normal.border_color = base.lightened(0.32)
    normal.shadow_color = Color(0, 0, 0, 0.35)
    normal.shadow_size = 7
    normal.content_margin_left = 10
    normal.content_margin_right = 10
    var down := normal.duplicate() as StyleBoxFlat
    down.bg_color = pressed
    down.border_color = pressed.lightened(0.3)
    down.shadow_size = 1
    b.add_theme_stylebox_override("normal", normal)
    b.add_theme_stylebox_override("hover", normal)
    b.add_theme_stylebox_override("pressed", down)
    b.focus_mode = Control.FOCUS_NONE
    b.mouse_filter = Control.MOUSE_FILTER_STOP
    b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
    b.add_theme_color_override("font_disabled_color", Color(1, 1, 1))

func _make_hold_button(parent: Control, caption: String, offset: Vector2, is_left: bool) -> void:
    var b := Button.new()
    b.text = caption
    b.size = Vector2(150, 126)
    b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
    b.position = offset
    _style_touch_button(b, Color(0.035, 0.20, 0.34, 0.94), Color(0.05, 0.42, 0.68, 1.0), 52)
    parent.add_child(b)
    touch_buttons["left" if is_left else "right"] = b

func _make_pedal_button(parent: Control, caption: String, offset: Vector2, is_gas: bool) -> void:
    var b := Button.new()
    b.text = caption
    b.size = Vector2(150, 126)
    b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
    b.position = offset
    if is_gas:
        _style_touch_button(b, Color(0.055, 0.34, 0.16, 0.96), Color(0.08, 0.55, 0.24, 1.0), 27)
    else:
        _style_touch_button(b, Color(0.42, 0.075, 0.065, 0.96), Color(0.68, 0.12, 0.09, 1.0), 24)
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
    obstacle.position = Vector3(road_curve(-115.0) + LANES[randi() % LANES.size()], -0.18, -115.0)
    add_child(obstacle)
    var paint: Color = [Color(0.9, 0.18, 0.12), Color(0.95, 0.65, 0.08), Color(0.65, 0.2, 0.8)][randi() % 3]
    _build_vehicle(obstacle, paint, false)
    obstacle.set_meta("traffic_speed", randf_range(20.0, 34.0))
    traffic.append(obstacle)

func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            var p: Vector2 = event.position
            var wheel: Control = touch_buttons["wheel"]
            if wheel.get_global_rect().has_point(p):
                active_touches[event.index] = "wheel"
                _update_steering_from_touch(p, wheel)
            else:
                for action in ["gas", "brake"]:
                    var button: Button = touch_buttons[action]
                    if button.visible and button.get_global_rect().has_point(p):
                        active_touches[event.index] = action
                        break
            _refresh_touch_controls()
        else:
            active_touches.erase(event.index)
            if not active_touches.values().has("wheel"):
                steering_input = 0.0
            _refresh_touch_controls()
    elif event is InputEventScreenDrag:
        if active_touches.get(event.index, "") == "wheel":
            _update_steering_from_touch(event.position, touch_buttons["wheel"])

func _update_steering_from_touch(screen_position: Vector2, wheel: Control) -> void:
    var center: Vector2 = wheel.global_position + wheel_center
    var offset: Vector2 = screen_position - center
    var radius := 72.0
    var clamped := offset.limit_length(radius)
    steering_input = clampf(clamped.x / radius, -1.0, 1.0)
    wheel_knob.position = wheel_center + clamped - wheel_knob.size * 0.5

func _refresh_touch_controls() -> void:
    left_held = false
    right_held = false
    gas_held = active_touches.values().has("gas")
    brake_held = active_touches.values().has("brake")

func _process(delta: float) -> void:
    if game_over:
        return
    var accelerating := gas_held or Input.is_action_pressed("ui_up")
    var reversing := brake_held or Input.is_action_pressed("ui_down")
    if accelerating:
        speed = move_toward(speed, 58.0, 25.0 * delta)
    elif reversing:
        if speed > 0.0:
            speed = move_toward(speed, 0.0, 42.0 * delta)
        else:
            speed = move_toward(speed, -20.0, 15.0 * delta)
    else:
        speed = move_toward(speed, 0.0, 3.2 * delta)

    # Smooth steering and vehicle-like lateral inertia.
    steering_angle = move_toward(steering_angle, steering_input, 3.8 * delta)
    var speed_factor := clampf(absf(speed) / 58.0, 0.0, 1.0)
    var travel_direction := 1.0 if speed >= 0.0 else -1.0
    var yaw_rate := steering_angle * (0.25 + speed_factor * 1.25) * travel_direction
    car.rotation.y = lerpf(car.rotation.y, -yaw_rate * 0.55, 4.0 * delta)
    lateral_velocity += steering_angle * speed_factor * 17.0 * travel_direction * delta
    lateral_velocity = move_toward(lateral_velocity, 0.0, (2.0 + absf(speed) * 0.12) * delta)
    car.position.x = clampf(car.position.x + lateral_velocity * delta, -5.65, 5.65)
    if absf(car.position.x) >= 5.64:
        lateral_velocity *= 0.25
    car.rotation.z = lerpf(car.rotation.z, -steering_angle * speed_factor * 0.10, 3.0 * delta)
    distance += maxf(speed, 0.0) * delta * 0.8
    sway_clock += delta
    for tree in trees:
        tree.position.z += speed * delta
        tree.position.x = road_curve(tree.position.z) + signf(tree.position.x - road_curve(tree.position.z)) * 9.8
        tree.rotation.z = sin(sway_clock * 1.8 + tree.position.z * 0.12) * 0.025
        if tree.position.z > 18.0:
            tree.position.z -= 204.0
        elif tree.position.z < -190.0:
            tree.position.z += 204.0
    road_scroll_offset = fposmod(road_scroll_offset + speed * delta / ROAD_LENGTH, 1.0)
    road_material.set_shader_parameter("road_scroll", road_scroll_offset)
    grass_material.set_shader_parameter("grass_scroll", road_scroll_offset * 0.72)
    for marking in road_markings:
        marking.position.z += speed * delta * 0.9
        var lane_x := -2.15 if marking.position.x < road_curve(marking.position.z) else 2.15
        marking.position.x = road_curve(marking.position.z) + lane_x
        if marking.position.z > 12.0:
            marking.position.z -= 190.0
        elif marking.position.z < -190.0:
            marking.position.z += 190.0
    spawn_timer -= delta
    if spawn_timer <= 0.0 and speed > 2.0:
        _spawn_traffic()
        spawn_timer = maxf(0.72, 1.5 - distance / 1800.0)
    for obstacle in traffic.duplicate():
        var traffic_speed: float = obstacle.get_meta("traffic_speed", 26.0)
        obstacle.position.z += (speed - traffic_speed) * delta
        var obstacle_lane := obstacle.position.x - road_curve(obstacle.position.z - (speed - traffic_speed) * delta)
        obstacle.position.x = road_curve(obstacle.position.z) + clampf(obstacle_lane, -4.25, 4.25)
        if obstacle.position.z > 13.0 or obstacle.position.z < -190.0:
            traffic.erase(obstacle)
            obstacle.queue_free()
            continue
        if absf(obstacle.position.z - car.position.z) < 2.2 and absf(obstacle.position.x - car.position.x) < 1.35:
            _end_game()
            return
    score_label.text = "ДИСТАНЦИЯ  %05d м    СКОРОСТЬ  %d" % [int(distance), int(absf(speed) * 6)]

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
    sway_clock = 0.0
    steering_angle = 0.0
    steering_input = 0.0
    lateral_velocity = 0.0
    if touch_buttons.has("wheel") and is_instance_valid(wheel_knob):
        wheel_knob.position = wheel_center - wheel_knob.size * 0.5
    car.position = Vector3(0, -0.18, 3)
    car.rotation = Vector3.ZERO
    message_label.text = ""
    var restart: Button = message_label.get_meta("restart_button")
    restart.visible = false
    score_label.text = "ДИСТАНЦИЯ  00000 м"
